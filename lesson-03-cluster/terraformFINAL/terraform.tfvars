proxmox_endpoint       = "https://pve.cloud.k21:8006/"
pve_node_name          = "pve-cl-01"
template_node_name     = "pve-cl-01"
pve_pool_id            = "VladyslavZhurakivskyi"
cloud_init_template_id = 9101
target_datastore_id    = "vms"

network_bridge  = "st233029"
network_gateway = null
dns_servers     = []

ssh_public_key_paths = [
  "~/.ssh/id_ed25519.pub",
]

nodes = {
  "l1b-cp1" = {
    vm_id        = 9231
    vcpu         = 2
    memory_mb    = 4096
    ipv4_address = "dhcp"
  }
  "l1b-worker1" = {
    vm_id        = 9232
    vcpu         = 2
    memory_mb    = 3072
    ipv4_address = "dhcp"
  }
  "l1b-worker2" = {
    vm_id        = 9233
    vcpu         = 2
    memory_mb    = 3072
    ipv4_address = "dhcp"
  }
}
