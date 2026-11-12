# SSH Role

Owns every SSH concern on a host: sshd hardening through drop-in files, and `authorized_keys` for root and for configured users. Variables and their defaults are documented in `meta/argument_specs.yml` and `defaults/main.yml`; this file covers only what they do not say.

## What it manages

- `/etc/ssh/sshd_config.d/99-ansible.conf`: authentication and keepalive settings. The main `sshd_config` is never edited.
- `/etc/ssh/sshd_config.d/55-ansible-listen.conf` and a sysctl drop-in, only while `ssh_listen_addresses` is set.
- Root's `authorized_keys` (additive) and the `authorized_keys` of every user in `users_list` with `ssh_keys: true` (exclusive).

## Behaviour worth knowing

- **Keys before configuration.** Keys are deployed before the hardening drop-in, so the operator's key is in place when password authentication is switched off.
- **Root keys are additive, user keys exclusive.** Root keeps keys added out of band for recovery, so a key removed from the inventory stays on root until removed by hand.
- **Root keys behind a symlink.** On Proxmox VE the file is a link into `/etc/pve`, where ownership cannot be set. With `ssh_root_keys_follow` the role appends in place and never rewrites a line. A key is matched by the key itself, so one stored with another comment, an options prefix or a CRLF ending is not appended again.
- **Foreign drop-ins.** sshd takes the first value it sees across `sshd_config.d` in lexical order, so a provider file that sorts before `99-ansible.conf` wins. Name such files in `ssh_remove_dropins`. The role asserts the effective `sshd -T` values after the reload and fails if they differ from the declared ones.
- **Listen addresses.** `ssh_listen_addresses` binds sshd to the declared addresses plus loopback, typically a tunnel address. The role also sets `net.ipv4.ip_nonlocal_bind`, because sshd can start before the tunnel interface exists and would otherwise come up on loopback only. An empty list removes the binding again.
- **First run of a VPS.** `vps:first-run` sets `ssh_listen_defer`, since the tunnel does not exist yet: the declaration stays, the binding is not applied. Its second step runs this role over the tunnel and applies it.
- **Listeners are checked on every run.** Where listen addresses are declared, the role compares sshd's listeners with them whatever tags the play was started with, and stops the play on a difference (a warning in a dry run or while the binding is deferred). A bootstrap whose follow-up never ran, or a hand edit, cannot go unnoticed.
- **Socket activation.** Where `ssh.socket` exists (Debian 13), the role disables it in favour of `ssh.service` and restarts the service once, so sshd owns its listener and later reloads work.
- **Reloads keep sessions.** Configuration changes reload sshd and a listen-address change restarts it; neither drops the running session. Handlers are flushed inside the role so the checks see the effective configuration.

## Tags

- `ssh`: whole role
- `ssh_keys`: `authorized_keys` for root and users
- `ssh_config`: drop-ins, listen addresses, socket activation and the checks

## Dependencies

- **users** role, before this one: it creates the accounts and home directories the per-user keys are written into.
