# @summary zfs snapshotter selection; unselected snapshotters are disabled or removed
class profile::platform::baseline::debian::zfs::snapshotter (
  Enum['pyznap', 'sanoid', 'zfs-auto-snapshot', 'none'] $type = 'pyznap',
  Hash    $settings         = {},
  Boolean $purge_unselected = false,
) {
  $default_settings = {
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
  $datasets = $default_settings + $settings

  $unselected = $purge_unselected ? {
    true    => 'absent',
    default => 'disabled',
  }

  class { 'profile::platform::baseline::debian::zfs::snapshotter::pyznap':
    ensure   => $type ? { 'pyznap' => 'present', default => $unselected },
    datasets => $datasets,
  }
  class { 'profile::platform::baseline::debian::zfs::snapshotter::sanoid':
    ensure   => $type ? { 'sanoid' => 'present', default => $unselected },
    datasets => $datasets,
  }
  class { 'profile::platform::baseline::debian::zfs::snapshotter::zfs_auto_snapshot':
    ensure => $type ? { 'zfs-auto-snapshot' => 'present', default => $unselected },
  }
}
