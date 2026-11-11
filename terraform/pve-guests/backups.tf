# A guest destroy strips its VMID from every job. Deriving the list from the
# guest definitions makes the next apply put it back.
resource "proxmox_backup_job" "job" {
  for_each = local.active_backup_jobs

  id       = each.key
  node     = var.pve_node_name
  schedule = each.value.schedule
  storage  = each.value.storage
  vmid     = sort(concat([for name in each.value.guests : local.guest_vm_ids[name]], each.value.extra_vmids))

  mode              = "snapshot"
  compress          = "zstd"
  notes_template    = each.value.notes
  notification_mode = "notification-system"
  prune_backups     = each.value.prune
  fleecing          = each.value.fleecing
}
