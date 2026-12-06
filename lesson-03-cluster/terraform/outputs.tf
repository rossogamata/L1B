output "vm_ids" {
  description = "Proxmox IDs for the cluster VMs."
  value = {
    for name, vm in proxmox_virtual_environment_vm.k8s_node : name => vm.vm_id
  }
}
