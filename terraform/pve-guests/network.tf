# Host-side networks that exist only to serve guests. Node management
# interfaces (vmbr0, the VLAN trunk, the management VLAN) stay with the
# installer and the operator; this file never touches them.
#
# The provider stages the interface in /etc/network/interfaces and reloads the
# node network configuration (ifreload), which applies only the diff.
resource "proxmox_network_linux_bridge" "bridge" {
  for_each = local.bridge_definitions

  node_name = var.pve_node_name
  name      = each.key
  address   = each.value.address
  mtu       = lookup(each.value, "mtu", null)
  comment   = lookup(each.value, "comment", null)
  autostart = true
  # A port-less bridge: traffic never leaves the node.
  ports      = []
  vlan_aware = false
}
