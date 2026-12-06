#cloud-config
hostname: ${name}
users:
  - name: ${ssh_user}
    groups: [sudo]
    sudo: ALL=(ALL) NOPASSWD:ALL
    shell: /bin/bash
    ssh_authorized_keys:
      - ${ssh_public_key}
write_files:
  - path: /etc/netplan/60-hostonly.yaml
    permissions: "0600"
    content: |
      network:
        version: 2
        ethernets:
          enp0s8:
            dhcp4: true
            dhcp4-overrides:
              use-routes: false
runcmd:
  - netplan apply
