class profile::platform::baseline::debian::zfs::snapshotter::zfs_auto_snapshot (
  Enum['present', 'disabled', 'absent'] $ensure,
) {
  # Its schedule lives in package-shipped cron files, so it can't be disabled
  # without removing it: anything but 'present' means uninstalled.
  package { 'zfs-auto-snapshot':
    ensure => $ensure ? { 'present' => installed, default => absent },
  }
}
