class nginx {
  package { 'nginx': ensure => installed }

  # Parents first; Ansible fills releases/ and the "current" symlink.
  file { ['/var/www', '/var/www/infraforge', '/var/www/infraforge/releases']:
    ensure => directory,
  }

  file { '/etc/nginx/sites-enabled/default':
    ensure  => absent,
    require => Package['nginx'],
    notify  => Service['nginx'],
  }

  file { '/etc/nginx/sites-available/infraforge':
    ensure  => file,
    content => template('nginx/infraforge.conf.erb'),
    require => Package['nginx'],
    notify  => Service['nginx'],
  }

  file { '/etc/nginx/sites-enabled/infraforge':
    ensure  => link,
    target  => '/etc/nginx/sites-available/infraforge',
    require => File['/etc/nginx/sites-available/infraforge'],
    notify  => Service['nginx'],
  }

  service { 'nginx':
    ensure  => running,
    enable  => true,
    require => Package['nginx'],
  }
}
