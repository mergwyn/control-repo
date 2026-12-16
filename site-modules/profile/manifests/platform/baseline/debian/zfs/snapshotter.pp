# @summary zfs snapshotter selection; unselected snapshotters are disabled or removed
class profile::platform::baseline::debian::zfs::snapshotter (
  Enum['pyznap', 'sanoid', 'none'] $type             = 'sanoid',
  Array[Enum['pyznap', 'sanoid']]  $standby          = [],
  Array[String]                    $pre_apt_datasets = ['/etc', '/usr', '/opt', '/boot', '/var/lib/dpkg', '/var/lib/apt'],
  Integer                          $pre_apt_keep     = 10,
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

  $hook_ensure = empty($pre_apt_datasets) ? { true => 'absent', default => 'file' }

  file { '/usr/local/sbin/zfs-preapt-snapshot':
    ensure => $hook_ensure,
    mode   => '0755',
    source => 'puppet:///modules/profile/zfs/zfs-preapt-snapshot.sh',
  }
  file { '/etc/apt/apt.conf.d/80-zfs-snapshot':
    ensure  => $hook_ensure,
    mode    => '0644',
    content => "DPkg::Pre-Invoke {\"[ -x /usr/local/sbin/zfs-preapt-snapshot ] && KEEP=${pre_apt_keep} /usr/local/sbin/zfs-preapt-snapshot ${join($pre_apt_datasets, ' ')} || true\"};\n",
  }
}
