# NFS Role

NFSv4.2-only server for Linux consumers on the private storage bridge, and the matching client automounts.

## Server

- `/etc/nfs.conf.d/zz-ansible.conf`: v3, v4.0, v4.1 and UDP off, `[nfsd] host=` bound to the storage address, thread count, `[nfsdcld] storagedir` on the data pool so a rebuilt server keeps its client-recovery database and honours the grace period.
- rpcbind and statd stopped and masked; mountd kept (nfsd upcalls) but without listeners. Only TCP 2049 is open.
- `/etc/exports` rendered from `nfs_exports`: one line per dataset by real path, explicit client addresses or CIDRs, `nfs_export_default_options` followed by the export's own options, and a pinned `fsid` UUID per export so NFSv4 file handles survive a rebuild. The role adds no options of its own: access mode and identity mapping (`rw`, `all_squash`, `anonuid`) are inventory policy, and an export declared without any gets the exportfs defaults (`ro,sync,root_squash`).
- `nfs-server` and `nfsdcld` gated on the exported paths being live mountpoints.
- `nfs_delegations_enabled: false` writes `fs.leases-enable=0` to `/etc/sysctl.d/90-ansible-nfs.conf` and applies it, so nfsd grants no delegations. The switch is host-wide: every program loses file leases. A delegation granted earlier stays until the client returns it.
- Post-start assertion: nfsd active, `/proc/fs/nfsd/versions` shows only `+4.2`, every export listed by `exportfs -v`.

ZFS `sharenfs` is never used; the zfs role forces it off so this file is the only export table.

## Client

`nfs_mounts` become fstab entries with the options the inventory declares (`nfs_mount_default_options`, or `options` on a mount), and their automount units are started immediately. The role ships no mount options. Bind the paths into containers; keep databases on local disk.

## Tags

- `nfs`: whole role
- `nfs_server`, `nfs_client`
