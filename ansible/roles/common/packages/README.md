# Packages Role

System package installation from sets declared in the inventory, with lock management for unattended-upgrades.

## Purpose

Installs the package sets a host selects, plus ad-hoc extras, with optional system upgrades and APT lock handling. The role ships no package names: sets are declared in group_vars or host_vars, and nothing is installed until a host selects one.

## Features

- Named package sets declared in the inventory, selected per host
- Per-host extra packages list
- Full system upgrade with autoremove/autoclean
- Unattended-upgrades lock management
- APT lock detection and waiting

## Variables

- `packages_fullupgrade` - Full system upgrade (default: `false`)
- `packages_sets` - Named package lists, `{ name: [pkg, ...] }` (default: `{}`)
- `packages_install_sets` - Names of the sets this host installs (default: `[]`); a name `packages_sets` does not declare fails the play
- `packages_extra_list` - Ad-hoc per-host packages (default: `[]`)

**APT Preferences Pins** (`packages_apt_pins`, default: `{}`):

Generic mechanism for pinning package versions via `/etc/apt/preferences.d/`. Keys are package names, values are dicts with:

- `version` (required) - Version glob, e.g. `"1.2.0*"`
- `priority` (optional, default `1001`) - Pin-Priority. `>= 1001` forces apt to downgrade if a higher version is installed.

Pins land before the system upgrade task, so they protect the upgrade and any subsequent apt operations. Defensive use case: block a known-broken upstream release from being pulled by `apt full-upgrade`.

## Workflow

### Lock Management

1. Stop unattended-upgrades service
2. Wait for APT locks to release (10s timeout per lock)
3. Verify all locks released
4. Perform package operations
5. Re-enable unattended-upgrades (always runs)

### Package Installation

1. Update APT cache
2. Full system upgrade (if enabled)
3. Install the selected sets and the extras in one transaction
4. Clean cache and autoremove

## Configuration Examples

### Declare Sets (group_vars) and Select Them (host_vars)

```yaml
packages_sets:
  base: [curl, git]
  shell: [ripgrep, fzf]
```

```yaml
packages_install_sets: [base, shell]
```

### Ad-Hoc Packages (host_vars)

```yaml
packages_extra_list:
  - htop
  - strace
```

## Lock Handling

The role handles APT locks automatically:

**Locks Monitored**:

- `/var/lib/dpkg/lock-frontend`
- `/var/lib/apt/lists/lock`
- `/var/cache/apt/archives/lock`

**Behavior**:

- Waits up to 10 seconds per lock
- Fails if locks not released after timeout
- Unattended-upgrades always re-enabled in cleanup

## Dependencies

None

## Notes

- Nothing is installed by default -- declare sets and select them via group_vars or host_vars
- A role that needs a package on the target installs it itself; sets are for what an operator wants on a host
- Runs in check mode, so a dry run shows packages that would be installed
- Full upgrade includes autoremove/autoclean
- Block/always pattern ensures unattended-upgrades always restarted
