# @summary zfs snapshotter selection; unselected snapshotters are disabled or removed
class profile::platform::baseline::debian::zfs::snapshotter (
  Enum['pyznap', 'sanoid', 'none'] $type             = 'sanoid',
  Array[Enum['pyznap', 'sanoid']]  $standby          = [],
  Hash                             $settings         = {},
  Hash                             $default_settings = {
    'default' => {
      'frequent' => '4',
      'hourly'   => '24',
      'daily'    => '7',
      'weekly'   => '4',
      'monthly'  => '3',
      'yearly'   => '0',
    },
    'rpool' => {
      'snap'  => 'no',
      'clean' => 'yes',
    },
    'rpool/ROOT' => {
      'snap' => 'yes',
    },
    'rpool/home' => {
      'snap' => 'yes',
    },
  }
) {
  if $type in $standby {
    fail("snapshotter type '${type}' cannot also be in standby")
  }

  $datasets = $default_settings + $settings
  # present if selected, disabled if staged in standby, otherwise absent

  $pyznap_state = $type ? {
    'pyznap' => 'present',
    default  => 'pyznap' in $standby ? { true => 'disabled', default => 'absent' },
  }
  $sanoid_state = $type ? {
    'sanoid' => 'present',
    default  => 'sanoid' in $standby ? { true => 'disabled', default => 'absent' },
  }

  $adopt_script = ($sanoid_state != 'absent') and ($pyznap_state != 'absent')
  class { 'profile::platform::baseline::debian::zfs::snapshotter::pyznap':
    ensure   => $pyznap_state,
    datasets => $datasets,
  }
  class { 'profile::platform::baseline::debian::zfs::snapshotter::sanoid':
    ensure       => $sanoid_state,
    datasets     => $datasets,
    adopt_script => $adopt_script,
  }

  $apt_hook = $type ? {
    'pyznap' => 'DPkg::Pre-Invoke {"if [ -x /usr/local/bin/pyznap ]; then /usr/local/bin/pyznap snap || true; fi"};',
    'sanoid' => 'DPkg::Pre-Invoke {"if [ -x /usr/sbin/sanoid ]; then /usr/sbin/sanoid --take-snapshots || true; fi"};',
    default  => undef,
  }

  $ensure_state = $apt_hook ? {
    undef   => 'absent',
    default => 'file',
  }
  file { '/etc/apt/apt.conf.d/80-zfs-snapshot':
    ensure  => $ensure_state,
    content => "${apt_hook}\n",
    mode    => '0644',
  }
}
