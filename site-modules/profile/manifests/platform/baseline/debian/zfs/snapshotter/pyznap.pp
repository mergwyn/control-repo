class profile::platform::baseline::debian::zfs::snapshotter::pyznap (
  Enum['present', 'disabled', 'absent'] $ensure,
  Hash $datasets,
) {
  $owner     = lookup('defaults::system_user')
  $group     = lookup('defaults::system_group')

  $configdir = '/etc/pyznap'
  $target    = '/opt/pyznap'
  $venv      = "${target}/venv"
  $link      = '/usr/local/bin/pyznap'
  $log       = '/var/log/pyznap.log'

  # scheduler runs only when selected; everything else stays until 'absent'
  $scheduler = $ensure ? { 'present' => 'present', default => 'absent' }

  cron::job { 'pyznap':
    ensure      => $scheduler,
    user        => root,
    minute      => '*/15',
    environment => ['PATH="/usr/bin:/bin:/usr/sbin:/sbin:/usr/sbin:/usr/local/bin"'],
    command     => "${venv}/bin/pyznap snap >> ${log} 2>&1",
  }

  if $ensure == 'absent' {
    # scheduler goes first, then the software and config
    Cron::Job['pyznap'] -> File[$link, $target, $configdir]

    file { $link: ensure => absent }
    file { [$target, $configdir]:
      ensure => absent,
      force  => true,
    }
    file { $log: ensure => absent }
    logrotate::rule { 'pyznap':
      ensure => absent,
      path   => $log,
    }
  } else {
    file { $configdir:
      ensure  => directory,
      owner   => $owner,
      group   => $group,
      require => Class['sssd'],
    }
    inifile::create_ini_settings($datasets, {
      path    => "${configdir}/pyznap.conf",
      require => File[$configdir],
    })

    file { $target:
      ensure  => directory,
      owner   => $owner,
      group   => $group,
      require => Class['sssd'],
    }
    -> python::pyvenv { $venv:
      ensure     => present,
      version    => 'system',
      systempkgs => true,
      owner      => $owner,
      group      => $group,
    }
    -> python::pip { 'pyznap':
      ensure       => '1.6.0',
      pkgname      => 'pyznap',
      pip_provider => 'pip',
      virtualenv   => $venv,
      owner        => $owner,
      group        => $group,
      timeout      => 1800,
    }

    file { $link:
      ensure    => link,
      target    => "${venv}/bin/pyznap",
      subscribe => Python::Pyvenv[$venv],
    }

    logrotate::rule { 'pyznap':
      path         => $log,
      rotate       => 7,
      rotate_every => 'day',
    }
  }
}
