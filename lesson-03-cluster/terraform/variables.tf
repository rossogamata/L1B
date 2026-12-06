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

variable "cloud_init_template_id" {
  description = "ID of the prepared Ubuntu 22.04 or 24.04 cloud-init VM template."
  type        = number
}

variable "target_datastore_id" {
  description = "Destination datastore for the cloned VM disks."
  type        = string
}

variable "vm_username" {
  description = "Cloud-init account created on every VM."
  type        = string
  default     = "ubuntu"
}

variable "vm_password" {
  description = "Password configured for the cloud-init account."
  type        = string
  sensitive   = true
}

variable "ssh_public_key_path" {
  description = "Path to the public SSH key on the Terraform operator's machine."
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "nodes" {
  description = "VM definitions. Use unique VM IDs; configure networking separately in Proxmox."
  type = map(object({
    vm_id     = number
    vcpu      = number
    memory_mb = number
  }))

  validation {
    condition     = length(var.nodes) >= 2
    error_message = "Define at least one control-plane VM and one worker VM."
  }
}
