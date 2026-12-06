
# -*- mode: ruby -*-
# vi: set ft=ruby :

Vagrant.configure("2") do |config|
  pub_key_path = File.expand_path("~/.ssh/infraforge_lab.pub")
  pub_key = File.exist?(pub_key_path) ? File.read(pub_key_path).strip : ""

  config.vm.define "web02" do |web02|
    web02.vm.box = "ubuntu/jammy64"
    web02.vm.hostname = "web02.lab.local"

    web02.vm.synced_folder ".", "/vagrant",
      type: "virtualbox",
      SharedFoldersEnableSymlinksCreate: false

    # Static host-only address, outside the existing DHCP pool.
    web02.vm.network "private_network",
      ip: "192.168.56.12",
      name: "VirtualBox Host-Only Ethernet Adapter"

    web02.vm.provider "virtualbox" do |vb|
      vb.name = "web02"
      vb.memory = 768
      vb.cpus = 1

      # Ensure adapter 1 is NAT, not bridged.
      vb.customize ["modifyvm", :id, "--nic1", "nat"]
    end

    web02.vm.provision "shell",
      path: "scripts/provision_web02.sh",
      privileged: true,
      env: {
        "INFRAFORGE_SSH_PUBKEY" => pub_key
      }
  end
end
