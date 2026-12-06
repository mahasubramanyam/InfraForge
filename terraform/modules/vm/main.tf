resource "virtualbox_vm" "this" {
  name   = var.name
  image  = var.image
  cpus   = var.cpus
  memory = "${var.memory_mb} mib"

  user_data = templatefile("${path.module}/cloud-init.tpl", {
    name           = var.name
    ssh_user       = var.ssh_user
    ssh_public_key = var.ssh_public_key
  })

  # Adapter 1: NAT (internet for apt). Adapter 2: host-only (cluster + host access).
  network_adapter {
    type = "nat"
  }

  network_adapter {
    type           = "hostonly"
    host_interface = var.host_interface
  }
}
