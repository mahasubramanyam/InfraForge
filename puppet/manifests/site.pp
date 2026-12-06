# Roles are assigned through Hiera using the Puppet certificate name.
$nodes = lookup('infraforge::nodes')
$node  = $nodes[$trusted['certname']]

if $node == undef {
  fail("No InfraForge node configuration found for ${trusted['certname']}")
}

$roles = $node['roles']

include base

# A machine can have multiple roles simultaneously.
if 'monitor' in $roles {
  include nagios
}

if 'lb' in $roles {
  include haproxy
}

if 'web' in $roles {
  include nginx
}

# The control role identifies the Puppet Server / Ansible control host.
