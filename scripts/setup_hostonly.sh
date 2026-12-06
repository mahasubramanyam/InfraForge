#!/usr/bin/env bash
# One-time VirtualBox host-only network + DHCP for InfraForge (VirtualBox 6.x style).
set -euo pipefail
VBoxManage list hostonlyifs | grep -q '^Name:.*vboxnet0' || VBoxManage hostonlyif create
VBoxManage hostonlyif ipconfig vboxnet0 --ip 192.168.56.1 --netmask 255.255.255.0
VBoxManage dhcpserver add --interface=vboxnet0 --server-ip=192.168.56.2 \
  --netmask=255.255.255.0 --lower-ip=192.168.56.100 --upper-ip=192.168.56.200 --enable 2>/dev/null \
  || VBoxManage dhcpserver modify --interface=vboxnet0 --enable
echo "vboxnet0 ready (192.168.56.0/24, DHCP .100-.200)"
