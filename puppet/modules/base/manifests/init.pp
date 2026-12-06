class base {
  package { ['curl', 'net-tools', 'htop', 'python3']:
    ensure => installed,
  }

  file { '/etc/motd':
    ensure  => file,
    content => "InfraForge node ${facts['networking']['hostname']} (${facts['os']['distro']['description']}) - managed by Puppet, manual edits will be reverted.\n",
  }
}
