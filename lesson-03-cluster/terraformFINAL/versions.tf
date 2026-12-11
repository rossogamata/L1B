terraform {
  required_version = ">= 1.9.0"

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.123.1"
    }
  }
}

provider "proxmox" {
  endpoint = var.proxmox_endpoint
  # Temporary for the isolated course lab's untrusted Proxmox certificate.
  insecure = true
}
