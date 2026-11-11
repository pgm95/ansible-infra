# Samba Role

Standalone SMB file server installation and configuration. Shares, global options, the local SID and the Samba users are declared in host_vars; a setting that is not declared stays at Samba's default.

## What it manages

- Packages: `samba` and `smbclient`. Discovery is opt-in: `samba_mdns_enabled` adds `avahi-daemon`, `avahi-utils` and `libnss-mdns` (Bonjour, which macOS uses to find shares and Time Machine targets), `samba_wsdd_enabled` adds `wsdd2` (WS-Discovery for Windows). NetBIOS and `nmbd` are always off.
- `/etc/samba/smb.conf` rendered from `samba_global` and from `samba_shares` merged over `samba_share_defaults`. The role fixes three `[global]` keys its own tasks depend on (`server role`, `disable netbios`, `smb ports`); both variables default to empty. A share with `recycle: true` gets the `vfs_recycle` module and `samba_recycle_options`. The file is validated with `testparm` before it is written.
- The local machine SID (`samba_local_sid`, from the secrets backend) applied with `net setlocalsid` when it differs; the Samba passwords of `samba_users`, created when missing and re-applied on every run.
- A `smbd` drop-in gating the daemon on `samba_required_mounts` being live mountpoints, so a failed pool import leaves it stopped instead of serving empty directories.

## Conventions

- Share paths are dataset mountpoints or directories inside them; `owner`/`group` on a share makes the role ensure the directory exists with that ownership without touching its mode.
- Policy lives in the inventory, not in the role: protocol and encryption floors, logging, printing, the vfs_fruit stack and share masks are all declared by the host. The vfs_fruit globals (`fruit:aapl`, `fruit:nfs_aces`, `fruit:copyfile`, `fruit:model`) are global-only in Samba, so they go in `samba_global`; Time Machine shares add `fruit:time machine` per share and need `fruit` in their `vfs objects`.
- Values are rendered verbatim: write Samba booleans as the strings `"yes"` and `"no"`.

## Tags

- `samba`: whole role
- `samba_install`: packages
- `samba_users`: SID and Samba user passwords
- `samba_config`: share directories and smb.conf
- `samba_service`: unit drop-in and services
