# ZFS Role

Configures ZFS on linux hosts that already have it installed.

## What it manages

- `/etc/hostid` assertion against `zfs_hostid`. The value is written before the first ZFS-capable boot (cloud-init vendor data on guests) because the SPL records it in the pool; a rebuilt guest with the same hostid imports its pool without `-f`.
- ARC ceiling and floor (`zfs_arc_max_gib`, `zfs_arc_min_gib`): modprobe file for the next boot, live sysfs write now.
- Boot import: the packaged `zfs-import@<pool>` unit (by-id, no cachefile) enabled per declared pool, stale instances disabled. A missing pool is imported now after a read-only discovery; a pool last accessed by another hostid fails the play instead of being forced.
- Pool health (ONLINE) and the `compatibility` property (asserted, never set).
- Datasets: created if absent, properties enforced, creation-only properties warn on mismatch, root ownership applied to the mountpoint only. With `zfs_shares_off`, `sharenfs`/`sharesmb` are forced off on every dataset (for hosts where the nfs and samba roles own sharing).
- Maintenance, only where declared: a monthly scrub timer for `zfs_scrub_pools` and a monthly trim timer for `zfs_trim_pools`, each with the packaged cron disabled for that pool through `org.debian:periodic-*`; `zed.rc` rendered from `zfs_zed_settings` when `zfs_zed_enabled`. A pool that is not listed keeps the packaged cron, an unmanaged ZED keeps the packaged `zed.rc`.

## Consumer gating

Native ZFS mounts have no systemd mount units, so `RequiresMountsFor` cannot bind to them. Roles that serve a dataset (nfs, samba, pbs) write a drop-in with `After=zfs-mount.service zfs.target` and `ConditionPathIsMountPoint=` per served path: the service stays stopped, not failed, when the pool is absent. Samba orders after `zfs-mount.service` only: the packaged `zfs-share.service` sits between `smbd` and `zfs.target`, so naming the target there would close an ordering cycle.

## Tags

- `zfs`: whole role
- `zfs_arc`, `zfs_import`, `zfs_datasets`, `zfs_maintenance`
