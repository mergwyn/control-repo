# @summary Installs shared bash libraries under /usr/local/lib/homelab
#
# @param dir  Install directory for the libraries
# @param libs File names under files/shell/ to install into $dir
class profile::app::shell_lib (
  Stdlib::Absolutepath $dir  = '/usr/local/lib/homelab',
  Array[String[1]]     $libs = ['log.sh'],
) {
  file { $dir:
    ensure => directory,
    owner  => 'root',
    group  => '0',   # TODO workaround for Darwin not having a root group
    mode   => '0755',
  }

  $libs.each |String[1] $lib| {
    file { "${dir}/${lib}":
      ensure       => file,
      owner        => 'root',
      group        => '0',   # TODO workaround for Darwin not having a root group
      mode         => '0644',
      source       => "puppet:///modules/profile/shell/${lib}",
      validate_cmd => '/usr/bin/env bash -n %',  # refuse to deploy a file with syntax errors
      require      => File[$dir],
    }
  }
}
