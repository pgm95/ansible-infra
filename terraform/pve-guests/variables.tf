variable "pve_download_storage" {
  description = "Proxmox datastore for templates and images"
  type        = string
}

variable "pve_node_name" {
  description = "Proxmox cluster node name"
  type        = string
}

variable "pve_host_addr" {
  description = "Proxmox host address for SSH"
  type        = string
}

variable "universal_pass" {
  description = "Universal password for root accounts"
  type        = string
  sensitive   = true
}

variable "ssh_authorized_keys" {
  description = "SSH public keys (newline-delimited string)"
  type        = string
  sensitive   = true
}

# ---------------------------------------------------------------------------
# Storage network | per-environment values from the mise profile
# ---------------------------------------------------------------------------

variable "storage_addr_pve" {
  description = "Hypervisor address on the storage bridge (CIDR)"
  type        = string
}

variable "storage_addr_fileserver" {
  description = "Storage VM address on the storage bridge (CIDR)"
  type        = string
}

variable "storage_addr_docker" {
  description = "Docker VM address on the storage bridge (CIDR)"
  type        = string
}

variable "fileserver_hostid" {
  description = "ZFS hostid of the storage VM, 8 hex digits. Written at first boot so a rebuilt VM imports its pool without -f"
  type        = string

  validation {
    condition     = can(regex("^[0-9a-f]{8}$", var.fileserver_hostid))
    error_message = "fileserver_hostid must be 8 lowercase hex digits."
  }
}
