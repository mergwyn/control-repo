#
#
class profile::openvox::agent {
  include sudo
  include profile::openvox::repo
  include profile::openvox::monitoring
  include profile::app::tools::bws

  $bws_token = Sensitive(lookup('secrets::bws::puppet_token'))
  file { '/etc/puppetlabs/puppet/bws_access_token':
    ensure    => file,
    owner     => 'root',
    group     => 'root',
    mode      => '0600',
    content   => $bws_token,
    show_diff => false,
  }

  # make sure we match server major version
  $ver = split($server_facts['serverversion'], '\.')
  $version = $ver[0]

  apt::pin { 'openvox':
    priority => 501,
    packages => 'openvox-agent',
    version  => "${ver[0]}*",
  }
# TODO: remove workaround
#  apt::pin { 'puppet-6.16':
#    priority => 999,
#    packages => 'puppet-agent',
#    version  => '6.16.*'
# }
  apt::pin { 'puppet-6.16': ensure => absent }
  package { 'puppetlabs-release-pc1': ensure => absent }

  include profile::openvox::termini

  file { '/etc/profile.d/puppet.sh':
    ensure  => file,
    content => "# Expand the PATH to include extra puppet binaries\nPATH=\$PATH:/opt/puppetlabs/puppet/bin\n",
  }

  if lookup('profile::app::zabbix::agent::enabled') {
    include sudo
    sudo::conf { 'openvox':
      content => 'zabbix  ALL=(root)      NOPASSWD:       /opt/puppetlabs/puppet/bin/ruby',
    }

    $ruby = '/opt/puppetlabs/puppet/bin/ruby'
    #$lastrunfile = "${settings::lastrunfile}" # TODO This gives the wrong value for some reason
    $lastrunfile = '/opt/puppetlabs/puppet/public/last_run_summary.yaml'
    $cmd  = "${ruby} -rjson -ryaml -e \"puts JSON.pretty_generate(YAML.load_file('${lastrunfile}'))\""
    zabbix::userparameters { 'puppet-health':
      content => "UserParameter=puppet.health[*],sudo ${cmd}\n",
    }
  }
}
