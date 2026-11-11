locals {
  ssh_keys = compact(split("\n", var.ssh_authorized_keys))

  # ---------------------------------------------------------------------------
  # LXC Definitions
  # ---------------------------------------------------------------------------

  lxc_definitions = {

    docker-lxc = {
      env_scope   = "prod"
      vm_id       = 103
      description = ""
      tags        = ["terraform", "docker"]
      os_version  = "debian-13"
      cores       = 2
      memory = {
        dedicated = 2048
        swap      = 2048
      }
      started           = false
      start_on_boot     = false
      startup_order     = 5
      disk_datastore_id = "zfs-lxc"
      idmap_uid         = 1000
      idmap_gid         = 1000
      password          = var.universal_pass
      disks = [
        { size = 8 },
        { size = 16, mp = "/data", backup = true, floating = true, slot = 0 },
      ]
      network = {
        bridge      = "vmbr0"
        vlan_id     = 40
        address     = "dhcp"
        mac_address = "BC:24:11:74:D4:08"
      }
      features = {
        fuse    = true
        nesting = true
        keyctl  = true
      }
      devices = [
        { path = "/dev/net/tun" },
      ]
      bind_mounts = []
    }

  }

  # ---------------------------------------------------------------------------
  # VM Definitions
  # ---------------------------------------------------------------------------

  vm_definitions = {

    # Storage VM: owns the sata pool through the passed-through JMB585 (prod).
    # net0 serves SMB on the lab VLAN, net1 carries NFS and PBS over the
    # port-less storage bridge. hostid is pinned so a rebuilt VM imports the
    # pool without -f; the value is per environment (mise profile).
    fileserver = {
      env_scope   = "prod"
      vm_id       = 110
      description = "Storage: ZFS, Samba, NFS, PBS"
      tags        = ["terraform", "storage"]
      os          = "debian-13"
      cores       = 6
      memory = {
        dedicated = 16384
        floating  = 0 # VFIO pins guest memory; ballooning is meaningless
      }
      on_boot           = true
      startup_order     = 1
      startup_up_delay  = 60
      machine           = "q35"
      bios              = "seabios"
      scsi_hardware     = "virtio-scsi-single"
      disk_datastore_id = "zfs-vm"
      hostid            = var.fileserver_hostid
      disks = [
        { size = 32, cache = "none", ssd = true, discard = "on", iothread = true, backup = false },
      ]
      hostpci = [
        { mapping = "SATA", pcie = true, rombar = false },
      ]
      network_devices = [
        { bridge = "vmbr0", vlan_id = 40, mac_address = "BC:24:11:AB:27:65", address = "dhcp" },
        { bridge = "vmbr1", mac_address = "BC:24:11:17:17:64", address = var.storage_addr_fileserver, mtu = 9000, queues = 4 },
      ]
      cloudinit = {
        username     = "root"
        password     = var.universal_pass
        datastore_id = "zfs-vm"
      }
      vendor_data_enabled = true
      vendor_datastore_id = "local"
    }

    # Dev twin of fileserver: same shape without the controller. The second
    # disk is a floating raw volume (no mp, so the vendor data leaves it
    # alone) that carries a pool named sata, created once by hand.
    fileserver-dev = {
      env_scope   = "dev"
      vm_id       = 200
      description = "Storage: ZFS, Samba, NFS, PBS (dev twin)"
      tags        = ["terraform", "storage"]
      os          = "debian-13"
      cores       = 4
      memory = {
        dedicated = 8192
        floating  = 0
      }
      on_boot           = true
      startup_order     = 1
      startup_up_delay  = 60
      machine           = "q35"
      bios              = "seabios"
      scsi_hardware     = "virtio-scsi-single"
      disk_datastore_id = "local-btrfs"
      hostid            = var.fileserver_hostid
      disks = [
        { size = 32, cache = "none", ssd = true, discard = "on", iothread = true, backup = false },
        { size = 32, cache = "none", ssd = true, discard = "on", iothread = true, backup = false, floating = true, slot = 1 },
      ]
      network_devices = [
        { bridge = "vmbr0", vlan_id = 40, mac_address = "BC:24:11:59:A4:74", address = "dhcp" },
        { bridge = "vmbr1", mac_address = "BC:24:11:17:17:C8", address = var.storage_addr_fileserver, mtu = 9000, queues = 4 },
      ]
      cloudinit = {
        username     = "root"
        password     = var.universal_pass
        datastore_id = "local-btrfs"
      }
      vendor_data_enabled = true
      vendor_datastore_id = "local-btrfs"
    }

    swarm-vm = {
      env_scope   = "prod"
      vm_id       = 102
      description = ""
      tags        = ["terraform", "swarm"]
      os          = "debian-13"
      cores       = 8
      memory = {
        dedicated = 20480
        floating  = 0
      }
      on_boot           = true
      startup_order     = 11
      machine           = "q35"
      bios              = "seabios"
      scsi_hardware     = "virtio-scsi-single"
      disk_datastore_id = "zfs-vm"
      disks = [
        { size = 16, cache = "none", ssd = true, discard = "on", iothread = true, backup = true },
        { size = 128, cache = "none", ssd = true, discard = "on", iothread = true, mp = "/data", backup = true, floating = true, slot = 0 },
      ]
      network_devices = [
        { bridge = "vmbr0", vlan_id = 40, mac_address = "BC:24:11:06:72:8C", address = "dhcp" },
      ]
      cloudinit = {
        username     = "root"
        password     = var.universal_pass
        datastore_id = "zfs-vm"
      }
      vendor_data_enabled = true
      vendor_datastore_id = "local"
    }

    swarm-gpu = {
      env_scope   = "prod"
      vm_id       = 104
      description = ""
      tags        = ["terraform", "swarm"]
      os          = "ubuntu-26"
      cores       = 8
      numa        = true
      started     = true
      memory = {
        dedicated = 16384
        floating  = 0
      }
      on_boot           = true
      startup_order     = 22
      machine           = "q35"
      bios              = "ovmf"
      scsi_hardware     = "virtio-scsi-single"
      kvm_arguments     = "-fw_cfg name=opt/ovmf/X-PciMmio64Mb,string=65536"
      rng_source        = "/dev/urandom"
      disk_datastore_id = "zfs-vm"
      disks = [
        { size = 16, cache = "none", ssd = true, discard = "on", iothread = true, backup = true },
        { size = 128, cache = "none", ssd = true, discard = "on", iothread = true, mp = "/data", backup = true, floating = true, slot = 1 },
      ]
      hostpci = [
        { mapping = "B50", pcie = true },
      ]
      network_devices = [
        { bridge = "vmbr0", vlan_id = 40, mac_address = "BC:24:11:9B:BE:DC", address = "dhcp" },
      ]
      cloudinit = {
        username     = "root"
        password     = var.universal_pass
        datastore_id = "zfs-vm"
      }
      vendor_data_enabled = true
      vendor_datastore_id = "local"
    }

    swarm-qdevice = {
      env_scope   = "prod"
      vm_id       = 106
      description = ""
      tags        = ["terraform", "swarm"]
      os          = "debian-13"
      cores       = 2
      memory = {
        dedicated = 4096
        floating  = 0
      }
      on_boot           = true
      startup_order     = 11
      machine           = "q35"
      bios              = "seabios"
      scsi_hardware     = "virtio-scsi-single"
      disk_datastore_id = "zfs-vm"
      disks = [
        { size = 8, cache = "none", ssd = true, discard = "on", iothread = true, backup = true },
        { size = 8, cache = "none", ssd = true, discard = "on", iothread = true, mp = "/data", backup = true, floating = true, slot = 2 },
      ]
      network_devices = [
        { bridge = "vmbr0", vlan_id = 40, mac_address = "BC:24:11:E2:2C:4D", address = "dhcp" },
      ]
      cloudinit = {
        username     = "root"
        password     = var.universal_pass
        datastore_id = "zfs-vm"
      }
      vendor_data_enabled = true
      vendor_datastore_id = "local"
    }

  }

  # ---------------------------------------------------------------------------
  # env_scope filtering | Resources without env_scope set will match both.
  # ---------------------------------------------------------------------------

  # ---------------------------------------------------------------------------
  # PCI and USB Mappings
  # ---------------------------------------------------------------------------
  # Hardware names guests attach by. A mapping may exist without a consumer.
  # existing marks a mapping that predates Terraform on the node and is
  # imported instead of created; importing one that is not there fails the plan.

  pci_mapping_definitions = {
    SATA = {
      env_scope = "prod"
      map = [
        { id = "197b:0585", iommu_group = 18, path = "0000:c1:00.0", subsystem_id = "197b:0000" },
      ]
    }
    B50 = {
      env_scope = "prod"
      existing  = true
      map = [
        { id = "8086:e212", iommu_group = 27, path = "0000:c9:00.0", subsystem_id = "8086:1114" },
      ]
    }
    Wi-Fi = {
      env_scope = "dev"
      existing  = true
      map = [
        { id = "14c3:0616", iommu_group = 17, path = "0000:04:00.0", subsystem_id = "14c3:c616" },
      ]
    }
  }

  usb_mapping_definitions = {
    Bluetooth = {
      env_scope = "dev"
      existing  = true
      map = [
        { id = "0e8d:c616", path = "1-5" },
      ]
    }
  }

  # ---------------------------------------------------------------------------
  # Linux bridges | host-side networks that exist to serve guests
  # ---------------------------------------------------------------------------
  # vmbr1 is a port-less storage bridge: NFS and PBS traffic between the host,
  # the storage VM and the docker VM stays in software on the node, never
  # touching the physical NICs or the router. Jumbo frames are safe because no
  # physical link is involved. The host address is per environment.

  bridge_definitions = {
    vmbr1 = {
      address = var.storage_addr_pve
      mtu     = 9000
      comment = "Storage (NFS, PBS)"
    }
  }

  # ---------------------------------------------------------------------------
  # Backup Jobs
  # ---------------------------------------------------------------------------
  # guests name entries in the definitions above, so a replaced guest is put
  # back in the job by the next apply. extra_vmids covers guests not managed
  # here.

  # Retention is the PBS prune job's (applications/pbs role); the vzdump job
  # keeps everything so the two never disagree. The storage VM is never in a
  # job: it hosts the target. existing marks a job that predates Terraform on
  # the node; it is imported instead of created (an import of a job that does
  # not exist fails the plan).

  backup_job_definitions = {
    prod = {
      env_scope   = "prod"
      schedule    = "03:00"
      storage     = "pbs-fileserver"
      guests      = ["docker-lxc", "swarm-vm", "swarm-gpu"]
      extra_vmids = ["100"]
      fleecing    = { enabled = true, storage = "zfs-vm" }
      notes       = "{{guestname}}"
      prune       = { keep-all = "1" }
    }
  }

  active_pci_mappings = {
    for name, cfg in local.pci_mapping_definitions :
    name => cfg
    if lookup(cfg, "env_scope", terraform.workspace) == terraform.workspace
  }

  active_usb_mappings = {
    for name, cfg in local.usb_mapping_definitions :
    name => cfg
    if lookup(cfg, "env_scope", terraform.workspace) == terraform.workspace
  }

  active_backup_jobs = {
    for name, cfg in local.backup_job_definitions :
    name => cfg
    if lookup(cfg, "env_scope", terraform.workspace) == terraform.workspace
  }

  guest_vm_ids = {
    for name, cfg in merge(local.lxc_definitions, local.vm_definitions) :
    name => tostring(cfg.vm_id)
  }

  active_lxc = {
    for name, cfg in local.lxc_definitions :
    name => cfg
    if lookup(cfg, "env_scope", terraform.workspace) == terraform.workspace
  }

  active_vm = {
    for name, cfg in local.vm_definitions :
    name => cfg
    if lookup(cfg, "env_scope", terraform.workspace) == terraform.workspace
  }

  # ---------------------------------------------------------------------------
  # Segment domains | mirrors the per-VLAN dnsmasq `domain=` ranges on the router
  # ---------------------------------------------------------------------------
  # The router is authoritative for resolution (options 6, 15 and 119). This map
  # exists only because Proxmox needs a search domain to build a guest's FQDN:
  # containers get it via `initialization.dns.domain`, VMs via the cloud-init
  # `fqdn:` derived from the same field. Without it Proxmox falls back to the
  # first token of the hypervisor's own resolv.conf search line.

  segment_domain = {
    "10" = "admin.home.arpa"
    "20" = "lan.home.arpa"
    "30" = "iot.home.arpa"
    "40" = "lab.home.arpa"
    "50" = "k8s.home.arpa"
  }

  # Per-guest domain: an explicit value wins, otherwise it is derived from the
  # VLAN the guest sits on. Computed once so the `dynamic "dns"` guard in vm.tf
  # and the block it renders cannot disagree.

  lxc_domain = {
    for name, cfg in local.active_lxc :
    name => try(cfg.dns.domain, lookup(local.segment_domain, tostring(lookup(cfg.network, "vlan_id", "")), null))
  }

  vm_domain = {
    for name, cfg in local.active_vm :
    name => lookup(cfg.cloudinit, "domain", lookup(local.segment_domain, tostring(lookup(cfg.network_devices[0], "vlan_id", "")), null))
  }

  # ---------------------------------------------------------------------------
  # Floating data volumes | holder guests own the data, real guests attach it
  # ---------------------------------------------------------------------------
  # Proxmox frees a volume on guest destroy only when the destroying guest's ID
  # equals the owner encoded in the volume name. One never-started holder per
  # guest type owns every disk marked `floating = true`; `slot` pins where the
  # disk lives on the holder (scsi<slot> on the VM holder, mp<slot> on the LXC
  # holder) so adding or removing a guest never moves another guest's volume.
  # Holder VMIDs are fixed per type; dev and prod are separate hypervisors.

  data_holder_vm_id  = 900
  data_holder_lxc_id = 901
  data_holder_os     = "debian-13" # LXC holder needs a template, never boots it

  lxc_floating = merge([
    for name, cfg in local.active_lxc : {
      for d in slice(cfg.disks, 1, length(cfg.disks)) : "${name}/${d.slot}" => {
        guest        = name
        slot         = d.slot
        size         = d.size
        mp           = d.mp
        backup       = lookup(d, "backup", true)
        datastore_id = lookup(d, "datastore_id", cfg.disk_datastore_id)
        holder_path  = "/${name}${d.mp}"
      } if lookup(d, "floating", false) && lookup(d, "mp", "") != ""
    }
  ]...)

  # A VM floating disk without mp is attached raw and never formatted by the
  # vendor data (a zpool member, for example); the guest owns its contents.
  vm_floating = merge([
    for name, cfg in local.active_vm : {
      for i, d in slice(cfg.disks, 1, length(cfg.disks)) : "${name}/${d.slot}" => {
        guest        = name
        slot         = d.slot
        index        = i + 1 # guest-side scsi index, keeps the by-id path stable
        size         = d.size
        mp           = lookup(d, "mp", "")
        backup       = lookup(d, "backup", true)
        datastore_id = lookup(d, "datastore_id", cfg.disk_datastore_id)
        cache        = d.cache
        ssd          = d.ssd
        discard      = d.discard
        iothread     = d.iothread
      } if lookup(d, "floating", false)
    }
  ]...)

  # Slot-ordered lists drive the holder blocks (map keys iterate lexically).
  lxc_floating_by_slot = values({ for k, f in local.lxc_floating : format("%03d", f.slot) => f })
  vm_floating_by_slot  = values({ for k, f in local.vm_floating : format("%03d", f.slot) => f })

  lxc_holder_datastore = try(local.lxc_floating_by_slot[0].datastore_id, null)

  # Read-back from the holders: volume ids the guests attach. Unknown until
  # the holder exists, empty when there is nothing floating.
  lxc_holder_volumes = try({
    for m in proxmox_virtual_environment_container.data_holder["holder"].mount_point : m.path => m.path_in_datastore
  }, {})

  vm_holder_disks = try({
    for hd in proxmox_virtual_environment_vm.data_holder["holder"].disk : hd.interface => hd
  }, {})

  # ---------------------------------------------------------------------------
  # OS image mapping | LXC templates and VM cloud images
  # ---------------------------------------------------------------------------
  # Downloads are gated on what the active workspace actually uses, so a node
  # never stores an image no guest on it references.

  used_lxc_os = toset([for cfg in values(local.active_lxc) : cfg.os_version])
  used_vm_os  = toset([for cfg in values(local.active_vm) : cfg.os])

  os_template = {
    "debian-13" = one(proxmox_download_file.debian_13_lxc[*].id)
  }

  vm_cloud_image = {
    "debian-13" = one(proxmox_download_file.debian_13_cloud[*].id)
    "ubuntu-26" = one(proxmox_download_file.ubuntu_26_cloud[*].id)
  }

}
