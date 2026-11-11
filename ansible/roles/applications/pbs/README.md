# PBS Role

Proxmox Backup Server on a Debian 13 guest, installed the way the official Debian guide does it and configured from declared data so a rebuilt guest comes back as the same server.

## Install phase (`tasks_from: install`, early in the play)

- Proxmox archive keyring, fetched over HTTPS once when absent (the keyring package owns the file afterwards), and the deb822 source for `pbs_repo_component` (`pbs-no-subscription` or `pbs-test`). The `pbs-enterprise` source is written disabled before the server package can create it enabled (every later `apt update` would otherwise fail with 401); the enterprise repository itself is not supported, it needs a subscription key.
- Postfix (a dependency of the server) preseeded for local delivery only.
- The `proxmox-backup` metapackage and `proxmox-mail-forward` with recommends off, plus whatever the inventory lists in `pbs_extra_packages` (ZFS userland, a mail client). The metapackage brings the Proxmox kernel with ZFS built in, which the zfs role then configures. `proxmox-mail-forward` turns root's local mail (ZED, smartd, cron) into `system-mail` notifications.
- One reboot into the Proxmox kernel, only in the run that installed it. A host that is up on another kernel without anything having been installed is not rebooted: the play stops and says so.
- With `pbs_remove_distribution_kernel` (off by default): the distribution kernel metapackages, leftover `linux-image-*` without `-pve`, and os-prober are removed once the Proxmox kernel runs.
- Optional dpkg holds (`pbs_packages_hold` with `pbs_held_packages`, both off by default): the inventory decides which packages stay pinned. Entries may be dpkg glob patterns, so the kernel can be held without naming its series.

## Config phase (`tasks_from: config`, late in the play)

- Daemons gated on the datastore paths being live mountpoints.
- Proxy certificate and key from the secrets backend (written without backup copies), fingerprint of the served file asserted; PVE pins that fingerprint, so it must not change on a rebuild.
- Datastores: an existing chunk store is re-adopted (`--reuse-datastore`), an empty dataset initialised; GC schedule, verify-new and comment kept in sync.
- One prune and one verify job per datastore, created when absent and updated when a declared option differs (retention lives here; the PVE job keeps everything). Each needs a `schedule`. A prune job's keep options are its whole policy: one that is no longer declared is removed.
- pbs-realm users, kept in sync. A password cannot be read back, so a short hash of it is appended to the user's comment and a rotated password is applied on the next run; the clients holding the old one (the PVE storage definition) must be updated with it.
- ACLs, added and never removed.
- Notification targets and matchers declared in `pbs_notification_targets` and `pbs_notification_matchers`: created when absent, brought back to their declared options on drift, never deleted. Both lists default to empty, which leaves the built-in `mail-to-root` target and `default-matcher` as the product ships them; to redirect or disable a built-in object, declare it by name.

## Why two phases

A role listed twice under `roles:` with different parameters runs both instances with the last parameters, so the playbook imports the phases with `import_role` from `pre_tasks` and `post_tasks` around the storage roles.
