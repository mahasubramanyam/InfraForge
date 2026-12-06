output "ip" {
  description = "Host-only (cluster) IPv4 address"
  value       = virtualbox_vm.this.network_adapter[1].ipv4_address
}
