resource "proxmox_hardware_mapping_pci" "pci" {
  for_each = local.active_pci_mappings

  name = each.key
  map = [
    for device in each.value.map : {
      id           = device.id
      iommu_group  = device.iommu_group
      node         = var.pve_node_name
      path         = device.path
      subsystem_id = device.subsystem_id
    }
  ]
}

resource "proxmox_hardware_mapping_usb" "usb" {
  for_each = local.active_usb_mappings

  name = each.key
  map = [
    for device in each.value.map : {
      id   = device.id
      node = var.pve_node_name
      path = device.path
    }
  ]
}
