output "nodes" {
  description = "All InfraForge nodes and their host-only IP addresses"
  value       = local.node_ips
}

output "load_balancer_url" {
  description = "HAProxy running on the existing Puppet master"
  value       = "http://192.168.56.10"
}

output "haproxy_stats_url" {
  value = "http://192.168.56.10:8404/stats"
}

output "nagios_url" {
  value = "http://192.168.56.10/nagios4"
}
