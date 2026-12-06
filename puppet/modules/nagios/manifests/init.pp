class nagios {
  $nodes = lookup('infraforge::nodes')

  package { ['nagios4', 'monitoring-plugins-basic', 'monitoring-plugins-standard']:
    ensure => installed,
  }

  # Custom cluster-aware plugin
  file { '/usr/lib/nagios/plugins/check_haproxy_cluster':
    ensure  => file,
    source  => 'puppet:///modules/nagios/check_haproxy_cluster.py',
    mode    => '0755',
    require => Package['monitoring-plugins-basic'],
  }

  file { '/etc/nagios4/conf.d/infraforge.cfg':
    ensure  => file,
    content => template('nagios/infraforge.cfg.erb'),
    require => [Package['nagios4'], File['/usr/lib/nagios/plugins/check_haproxy_cluster']],
    notify  => Service['nagios4'],
  }

  service { 'nagios4':
    ensure  => running,
    enable  => true,
    require => Package['nagios4'],
  }
}
