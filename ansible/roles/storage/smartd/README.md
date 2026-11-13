# smartd Role

SMART monitoring for the disks a host actually owns. On the storage VM the passed-through controller exposes real disks with serials and SMART; on a dev twin with virtual disks the role finds nothing SMART-capable and leaves the daemon stopped with a warning instead of failing.

- `smartd.conf` with a single `DEVICESCAN` line carrying the declared directives (`smartd_devicescan_options`: attributes, self-test schedule, temperature limits). Without a declaration the packaged file is left alone. Mail is opt-in (`smartd_mail_to`): with a recipient the role installs the `mail` command the packaged warning script calls, and delivery beyond that is the host's MTA. Without a recipient the findings stay in the journal.
- A drop-in clears the `ConditionVirtualization=no` the Proxmox build of smartmontools ships.
- A udev rule raises the SCSI command timeout of ATA disks when `smartd_ata_timeout` is set (0, the default, leaves the kernel's 30 s): drives without SCT ERC can take longer than the 30 s default on a bad sector, and the kernel would otherwise reset the link and fault the vdev.

The unit is `smartmontools.service`; `smartd.service` is an alias that exists only while the unit is enabled.
