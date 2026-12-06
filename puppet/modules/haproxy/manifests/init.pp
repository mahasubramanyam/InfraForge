class haproxy {
  $nodes = lookup('infraforge::nodes')
  $web_nodes = $nodes.filter |$name, $n| {
    'web' in $n['roles']
  }

  package { ['haproxy', 'socat']:
    ensure => installed,
  }

  file { '/etc/haproxy/haproxy.cfg':
    ensure       => file,
    content      => template('haproxy/haproxy.cfg.erb'),
    validate_cmd => '/usr/sbin/haproxy -c -f %',
    require      => Package['haproxy'],
    notify       => Service['haproxy'],
  }

  service { 'haproxy':
    ensure  => running,
    enable  => true,
    require => Package['haproxy'],
  }
}
