# Objects that already exist on a host before Terraform manages them, flagged
# existing = true in their definition. An import into an address already in
# state is a no-op; an import of an object the node does not have fails the
# plan, which is why new objects are not listed here.

import {
  for_each = { for name, cfg in local.active_pci_mappings : name => cfg if lookup(cfg, "existing", false) }
  to       = proxmox_hardware_mapping_pci.pci[each.key]
  id       = each.key
}

import {
  for_each = { for name, cfg in local.active_usb_mappings : name => cfg if lookup(cfg, "existing", false) }
  to       = proxmox_hardware_mapping_usb.usb[each.key]
  id       = each.key
}

import {
  for_each = { for name, cfg in local.active_backup_jobs : name => cfg if lookup(cfg, "existing", false) }
  to       = proxmox_backup_job.job[each.key]
  id       = each.key
}
