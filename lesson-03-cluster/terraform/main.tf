locals {
  ssh_public_key = trimspace(file(pathexpand(var.ssh_public_key_path)))
}

resource "proxmox_virtual_environment_vm" "k8s_node" {
  for_each    = var.nodes
  name        = each.key
  description = "L1B Kubernetes training node managed by Terraform"
  node_name   = var.pve_node_name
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

  agent {
    enabled = false
  }

  initialization {
    datastore_id = var.target_datastore_id

    user_account {
      username = var.vm_username
      password = var.vm_password
      keys     = [local.ssh_public_key]
    }
  }

  stop_on_destroy = true

  lifecycle {
    ignore_changes = [started]
  }
}
