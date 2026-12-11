variable "proxmox_endpoint" {
  description = "Base URL of the Proxmox VE API, including https:// and port 8006."
  type        = string

  validation {
    condition     = startswith(var.proxmox_endpoint, "https://")
    error_message = "Use an HTTPS Proxmox endpoint."
  }
}

variable "pve_node_name" {
  description = "Destination Proxmox node that will host the new VMs."
  type        = string
}

variable "template_node_name" {
  description = "Source Proxmox node that contains the cloud-init template."
  type        = string
}

variable "pve_pool_id" {
  description = "ID of the Proxmox VE resource pool where cloned VMs will be placed."
  type        = string

  validation {
    condition     = length(trimspace(var.pve_pool_id)) > 0
    error_message = "Specify a non-empty Proxmox resource pool ID."
  }
}

variable "cloud_init_template_id" {
  description = "ID of the prepared Ubuntu 22.04 cloud-init VM template."
  type        = number
}

variable "target_datastore_id" {
  description = "Destination datastore for the cloned VM disks and cloud-init drives."
  type        = string
}

variable "network_bridge" {
  description = "Proxmox network bridge attached to every cloned VM."
  type        = string
  default     = "st233029"
}

variable "network_gateway" {
  description = "IPv4 default gateway used only when a node has a static ipv4_address (ignored for dhcp)."
  type        = string
  default     = null
}

variable "dns_servers" {
  description = "Optional DNS servers for cloud-init (leave empty for DHCP)."
  type        = list(string)
  default     = []
}

variable "ssh_public_key_paths" {
  description = "List of paths to public SSH keys (.pub) installed into authorized_keys on every cloned VM."
  type        = list(string)
  default     = ["~/.ssh/id_ed25519.pub"]

  validation {
    condition     = length(var.ssh_public_key_paths) >= 1
    error_message = "Provide at least one public SSH key path."
  }
}

variable "nodes" {
  description = "VM definitions. Use unique VM IDs; set ipv4_address to 'dhcp' or static CIDR."
  type = map(object({
    vm_id        = number
    vcpu         = number
    memory_mb    = number
    ipv4_address = optional(string, "dhcp")
  }))

  validation {
    condition     = length(var.nodes) >= 2
    error_message = "Define at least one control-plane VM and one worker VM."
  }
}
