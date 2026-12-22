# Ansible Infrastructure Automation

Automation for configuring Proxmox VE hypervisors and for provisioning and configuring their VMs and LXC containers, VPS servers, and Docker Swarm clusters.
Uses [Terraform](https://github.com/bpg/terraform-provider-proxmox) for Proxmox guest lifecycle and Ansible for hypervisor and guest configuration.
[Mise](https://mise.jdx.dev) handles task management, tool versioning, and environment isolation.
Supports multi-environment deployments (dev/prod) with SOPS + age secret encryption.

## Prerequisites

- [mise](https://mise.jdx.dev)
- Proxmox host accessible via SSH
- VPS if public-facing host is needed (acts as a WireGuard endpoint and TCP relay, not a cluster member)
- A router that terminates the WireGuard tunnel and serves DHCP/DNS for the guest VLANs

## Getting Started

```bash
mise trust && mise run env:setup
mise run sops:init
mise run validate
```

## Architecture

### Responsibility Boundary

**Terraform** owns Proxmox guest lifecycle, plus what exists on a hypervisor only to serve guests: bridges, PCI and USB resource mappings, and backup jobs. Resource definitions (VMIDs, disk layouts, network, device passthrough, bind mounts) live in `terraform/pve-guests/locals.tf`. Environment scoping uses Terraform workspaces aligned to `MISE_ENV`.

**Ansible** owns everything else: the configuration of the hypervisors themselves, and guest provisioning and configuration, i.e. everything after a guest exists and is reachable via SSH.

A full build therefore runs in that order: the hypervisor (`mise run ansible:deploy pve`), Terraform (`mise run tf apply`), then the guest groups.
The Ansible tasks take the group as their first argument; `mise run ansible:deploy --help` lists the groups and options.

### Floating Data Volumes

PVE guest root disks are disposable and a rebuild is routine. Data disks would normally die with the guest that owns them, so disks marked `floating = true` (with an explicit `slot`) in `terraform/pve-guests/locals.tf` are owned by a never-started holder guest per type and attached to the real guest by reference. Proxmox frees a volume on destroy only when the destroying guest owns it, so guests can be replaced or destroyed and recreated with their data intact. Existing volumes are migrated without copying via `qm disk move` / `pct move-volume` with `--target-vmid`, then the holder is imported into Terraform.

### Environment Separation

`MISE_ENV` (dev/prod) controls the active environment via mise's profile system.
All env-specific values and secrets come from mise profile configs (`.mise/config.<env>.toml`).

Terraform uses workspaces (`TF_WORKSPACE`) aligned to `MISE_ENV` for state isolation.

Ansible is fully environment-agnostic. A single inventory serves both environments.
  > If an Ansible var needs to differ per environment, use `lookup('env', 'VAR')`.

### Variable Precedence

Configuration follows Ansible-native precedence (later overrides earlier):

1. **Role Defaults** (`ansible/roles/*/defaults/main.yml`): user-tunable inputs only, empty or neutral, so a setting nobody declared stays as the product ships it. What this lab wants is declared in group_vars or host_vars
2. **Group vars** (`ansible/group_vars/`): shared defaults per host type
3. **Host-Specific** (`ansible/host_vars/`): per-host overrides
4. **Command-Line** (`--extra-vars`): runtime overrides (highest priority)

### Inventory

All hosts are defined statically in `ansible/hosts.yml`. Host_vars are auto-loaded from the flat `ansible/host_vars/` directory (filename matches hostname).

| Group | Type | Description |
|-------|------|-------------|
| `vps` | Static | VPS/bare-metal hosts |
| `lxc` | Static | Proxmox LXC containers (lifecycle via Terraform) |
| `vm` | Static | Proxmox VMs (lifecycle via Terraform) |
| `pve` | Static | Proxmox VE hypervisors |
| `swarm` | Dynamic | Populated at runtime by `swarm.yml` discovery |

The **swarm** group is assembled at runtime by iterating all inventory groups and filtering for `docker_swarm_enabled: true`. Hosts with `env_scope` not matching `MISE_ENV` are skipped.

### Secrets

Secrets are managed with SOPS + age and loaded as environment variables by mise's `_.file` directive.

- Ansible consumes them via `lookup('env', ...)` in vars.
- Terraform consumes them via `TF_VAR_*` env vars.

| Secret | Location | In Git |
|--------|----------|--------|
| Shared secrets | `.secrets/shared.sops.yaml` | Yes (encrypted) |
| Dev secrets | `.secrets/dev.sops.yaml` | Yes (encrypted) |
| Prod secrets | `.secrets/prod.sops.yaml` | Yes (encrypted) |
| Age private key | `age.key` | No (gitignored) |

  > Use `mise run sops:edit <file>` to edit secrets.

## Playbook Design

### VPS Provisioning (`vps.yml`)

Single-play playbook that connects to VPS hosts via SSH and applies system, network, and application roles. Uses a hybrid `tasks:` + `roles:` execution pattern. SSH hardening runs in `tasks:` with an immediate handler flush (to avoid lock-out mid-play), while remaining roles run in the standard `roles:` section.

First-time provisioning uses password auth (`mise run ansible:first-run:vps`), which overrides `ansible_host` with the public IP and defers the sshd binding, since the tunnel does not exist yet. The same task then runs the ssh role once more over the tunnel to apply the binding.
Subsequent runs (`mise run ansible:deploy vps`) go over the WireGuard tunnel by hostname and bind sshd to the tunnel address plus loopback.

### Hypervisor Configuration (`pve.yml`)

Single-play playbook that configures the Proxmox VE hosts: apt sources, the kernel command line, vfio passthrough binding, sysctl, the LXC idmap delegation, ZFS, and the host-level API objects (storage, datacenter options, users and ACLs, ACME, notifications). It never reboots a host: a boot-time change leaves a reboot marker, and each run compares the running state with what is declared.

A hypervisor that does not have the keys yet is bootstrapped with `mise run ansible:first-run:pve` (root password); later runs use `mise run ansible:deploy pve`.

### LXC and VM Provisioning (`lxc.yml`, `vm.yml`)

Single-play playbooks that connect to guests via SSH and apply provisioning roles. Guest lifecycle (create/destroy) is managed by Terraform - these playbooks only handle configuration after the guest exists.

Each playbook:

- Filters hosts by `env_scope` via shared `filter_env.yml` in pre_tasks
- Applies roles: users, SSH, packages, timezone, DNS, dotfiles, Docker, etc.
- VM-specific roles include firmware, NTP, the storage stack (ZFS, smartd, NFS, Samba, Proxmox Backup Server) and the firewall
- `vm.yml` waits for cloud-init to finish before any role runs, so a deploy right after `tf apply` never provisions a half-initialised root

DNS on every guest is DHCP-driven (`net_dns_mode: dhcp`): the router owns resolution, Terraform supplies the per-VLAN search domain Proxmox needs to build the FQDN, and the dns role removes the writers that would otherwise overwrite it.

### Storage VM (`fileserver`)

The fileserver is a VM with the SATA controller passed through. It owns the `sata` ZFS pool, serves it over SMB to the LAN and over NFSv4.2 to the docker VM on a private storage bridge, and hosts Proxmox Backup Server as the hypervisor's backup target. It is stateless: `tf apply -replace=...` plus `ansible:deploy vm` rebuilds it from the repo and the secrets, and the pool keeps the data, the backup datastore and the NFS client-recovery database. The dev twin runs the same roles on a virtual disk.

### Docker Swarm (`swarm.yml`)

Swarm requires cross-host orchestration that doesn't fit the standard provision-per-host pattern, so it uses a dedicated four-play playbook:

1. **Discover** (localhost): iterates inventory groups for `docker_swarm_enabled: true`, validates exactly one init node with `docker_swarm_init: true`, and registers hosts to the dynamic `swarm` group.
2. **Bootstrap** (`hosts: swarm`, `serial: 1`): includes the `applications/docker` role's `swarm` tasks. Each node reads its own Swarm state via `docker info`, picks one action (init / join / tokens / noop), and applies labels and availability.
3. **Display Cluster Status** (localhost, `tags: [status]`): queries the init manager and prints a node summary; warns on any non-Ready nodes. Runs with every swarm deploy and standalone via `ansible:swarm-status`.
4. **Reset** (`hosts: swarm`, parallel, `tags: [reset, never]`): every reachable node force-leaves whatever swarm it is in. Tears down the cluster entirely; safe to re-bootstrap immediately after.

#### Things to Watch Out For

**Serial bootstrap is mandatory.** The bootstrap play runs `serial: 1`. Parallel joins can cause split-brain during Raft elections.

**Daemon config is written at provisioning time.** `daemon.json` comes from the deploy of the host's own group, not from the swarm deploy, so variables that feed it belong in host_vars, not in swarm group_vars. If the overlay ever rides a tunnel again, `docker_mtu` is the transport MTU; Docker subtracts the VXLAN overhead itself.

**Node identity lives on `/data`.** Docker's data root and containerd's root sit on the floating data disk, so a rebuilt node comes back with its previous swarm identity and rejoins on its own; a swarm deploy after a rebuild should report `noop`. Both daemons are ordered after that mount (`RequiresMountsFor`) and the docker role verifies their open state files are on it, because a daemon that starts before a `nofail` mount initialises silently on the root disk.

**Replacing nodes.** Drain the node, replace it with `tf apply -replace=...`, run `ansible:deploy vm -l <node>`, confirm it is Ready with its original node ID, then set it active. One manager at a time keeps quorum. Terraform's guest destroy purges the VMID from Proxmox backup jobs; the jobs are defined in Terraform from the guest definitions, so the next apply puts it back.

**State is read via `docker info`.**
The role avoids `community.docker.docker_swarm_info` for discovery as the module conflates "not in swarm" and "worker member" into the same error without populating local-state fields.

## Adding New Hosts

### VPS

1. Add the host to `ansible/hosts.yml` under the `vps` group.
2. Create `ansible/host_vars/<hostname>.yml`.
3. Ensure `VPS_PUBLIC_IP` is set in the environment's SOPS secrets (`.secrets/{dev,prod}.sops.yaml`).
4. Run `mise run ansible:first-run:vps` for initial password-based provisioning (connects via public IP automatically).

### LXC Container

1. Add the resource definition to `terraform/pve-guests/locals.tf` (`lxc_definitions` map).
2. Add the host to `ansible/hosts.yml` under the `lxc` group.
3. Create `ansible/host_vars/<hostname>.yml` with provisioning variables.
4. Run `mise run tf apply` to create the guest, then `mise run ansible:deploy lxc`.

### Virtual Machine

1. Add the resource definition to `terraform/pve-guests/locals.tf` (`vm_definitions` map).
2. Add the host to `ansible/hosts.yml` under the `vm` group.
3. Create `ansible/host_vars/<hostname>.yml` with provisioning variables.
4. Run `mise run tf apply` to create the guest, then `mise run ansible:deploy vm`.

### Swarm Node

1. In the host's existing host_vars, set `docker_swarm_enabled: true` and `docker_swarm_role: manager|worker`.
2. Exactly one manager node must have `docker_swarm_init: true`.
3. Run `mise run ansible:deploy swarm`.

## Validation

`mise run validate` runs all hooks configured in [pre-commit](.config/pre-commit.yaml)

A [JSON schema](`ansible/schemas/host.schema.json`) validates host_vars structure covering all role variables.
