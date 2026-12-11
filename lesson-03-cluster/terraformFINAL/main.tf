locals {
  ssh_public_keys = [
    for key_path in var.ssh_public_key_paths : trimspace(file(pathexpand(key_path)))
  ]
}

resource "proxmox_virtual_environment_vm" "k8s_node" {
  for_each    = var.nodes
  name        = each.key
  description = "L1B Kubernetes node managed by Terraform (Template 9101, SCSI1 Cloud-Init, QEMU Agent, SSH key only)"
  node_name   = var.pve_node_name
  pool_id     = var.pve_pool_id
  vm_id       = each.value.vm_id
  started     = false
  tags        = ["l1b", "kubernetes", "terraform"]

  clone {
    vm_id        = var.cloud_init_template_id
    node_name    = var.template_node_name
    datastore_id = var.target_datastore_id
    full         = true
  }

  cpu {
    cores = each.value.vcpu
  }

  memory {
    dedicated = each.value.memory_mb
  }

  network_device {
    bridge = var.network_bridge
    model  = "virtio"
  }

  agent {
    enabled = true
  }

  initialization {
    datastore_id = var.target_datastore_id
    interface    = "scsi1"

    ip_config {
      ipv4 {
        address = each.value.ipv4_address
        gateway = each.value.ipv4_address == "dhcp" ? null : var.network_gateway
      }
    }

    dynamic "dns" {
      for_each = length(var.dns_servers) > 0 ? [1] : []
      content {
        servers = var.dns_servers
      }
    }

    user_account {
      keys = local.ssh_public_keys
    }
  }

  stop_on_destroy = true

  lifecycle {
    ignore_changes = [started]
  }
}
