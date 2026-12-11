output "vm_ids" {
  description = "Proxmox IDs for the cluster VMs."
  value = {
    for name, vm in proxmox_virtual_environment_vm.k8s_node : name => vm.vm_id
  }
}

output "pool_id" {
  description = "Proxmox resource pool where the VMs were cloned."
  value       = var.pve_pool_id
}
