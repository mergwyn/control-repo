class profile::platform::baseline::debian::zfs::snapshotter::sanoid (
  Enum['present', 'disabled', 'absent'] $ensure,
  Boolean                               $adopt_script = false,
  Hash                                  $datasets,
) {
  $keymap = { 'snap' => 'autosnap', 'clean' => 'autoprune', 'frequent' => 'frequently' }

  file { '/usr/local/sbin/adopt-pyznap-snapshots':
    ensure => $adopt_script ? { true => 'file', default => absent },
    owner  => 'root',
    group  => 'root',
    mode   => '0750',
    source => 'puppet:///modules/profile/zfs/adopt-pyznap-snapshots.sh',
  }

  case $ensure {
    'present': {
      package { 'sanoid': ensure => installed }
      -> file { '/etc/sanoid/sanoid.conf':
        ensure  => file,
        mode    => '0644',
        content => epp('profile/sanoid.conf.epp', { datasets => $datasets, keymap => $keymap }),
      }
      ~> service { 'sanoid.timer':
        ensure => running,
        enable => true,
      }
    }
    'disabled': {
      service { 'sanoid.timer':
        ensure => stopped,
        enable => false,
      }
    }
    'absent': {
      service { 'sanoid.timer':
        ensure => stopped,
        enable => false,
      }
      -> file { '/etc/sanoid/sanoid.conf': ensure => absent }
      -> package { 'sanoid': ensure => purged }
    }
    default: {}
  }
}
