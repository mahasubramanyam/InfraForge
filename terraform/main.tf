locals {
  # Vagrant provisions only WEB02 with its verified static host-only IP.
  # The master and agent are existing VirtualBox machines.

  web02_ip_path   = var.web02_ip_file != "" ? var.web02_ip_file : "${path.module}/web02_ip.txt"
  web02_ip_exists = fileexists(local.web02_ip_path)
  web02_ip        = local.web02_ip_exists ? trimspace(file(local.web02_ip_path)) : ""
  web02_ip_valid  = local.web02_ip == "192.168.56.12"

  ssh_private_key = "/home/maha/.ssh/infraforge_lab"

  existing_nodes = {
    "puppet-master.lab.local" = {
      ip    = "192.168.56.10"
      roles = ["control", "monitor", "lb"]
      user  = "maha"
    }

    "puppet-agent.lab.local" = {
      ip    = "192.168.56.11"
      roles = ["web"]
      user  = "maha"
    }
  }

  nodes = merge(
    local.existing_nodes,
    {
      "web02.lab.local" = {
        ip    = local.web02_ip
        roles = ["web"]
        user  = var.ssh_user
      }
    }
  )

  node_ips = {
    for name, node in local.nodes : name => node.ip
  }

  groups = {
    for role in ["control", "monitor", "lb", "web"] :
    role => sort([
      for name, node in local.nodes : name
      if contains(node.roles, role)
    ])
  }

  node_users = {
    for name, node in local.nodes : name => node.user
  }
}

resource "local_file" "ansible_inventory" {
  filename             = "${path.module}/../ansible/inventory/hosts.ini"
  file_permission      = "0644"
  directory_permission = "0755"

  content = templatefile("${path.module}/templates/inventory.tpl", {
    groups = local.groups
    ips    = local.node_ips
    users  = local.node_users
    key    = local.ssh_private_key
  })

  lifecycle {
    precondition {
      condition     = local.web02_ip_exists && local.web02_ip_valid
      error_message = "Missing or invalid WEB02 IP in ${local.web02_ip_path}. Expected WEB02 static host-only IP: 192.168.56.12. Verify Vagrant provisioning."
    }
  }
}

resource "local_file" "puppet_data" {
  filename             = "${path.module}/../puppet/data/common.yaml"
  file_permission      = "0644"
  directory_permission = "0755"

  content = yamlencode({
    "infraforge::nodes" = {
      for name, node in local.nodes : name => {
        ip    = node.ip
        roles = node.roles
      }
    }
  })

  lifecycle {
    precondition {
      condition     = local.web02_ip_exists && local.web02_ip_valid
      error_message = "Missing or invalid WEB02 IP in ${local.web02_ip_path}. Expected WEB02 static host-only IP: 192.168.56.12. Verify Vagrant provisioning."
    }
  }
}
