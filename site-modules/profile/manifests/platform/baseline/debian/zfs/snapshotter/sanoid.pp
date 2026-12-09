# @summary Installs sanoid and renders /etc/sanoid/sanoid.conf.
#
# @param ensure
#   'present' installs sanoid and runs its timer. 'disabled' installs it with
#   the timer stopped. 'absent' removes it.
# @param templates
#   Named retention templates, written as `[template_<name>]` sections.
# @param datasets
#   Effective dataset settings built by `profile::platform::baseline::debian::zfs::snapshotter`.
#   Each entry holds the template name, the snap, clean and recursive flags, and
#   any retention overrides.
# @param frequent_period
#   Minutes between 'frequent' snapshots.
#
# @example Declared by the snapshotter class
#   class { 'profile::platform::baseline::debian::zfs::snapshotter::sanoid':
#     ensure    => 'present',
#     templates => { 'default' => { 'daily' => 7 } },
#     datasets  => { 'rpool/home' => {
#       'template' => 'default', 'snap' => true, 'clean' => true,
#       'recursive' => true, 'overrides' => {} } },
#   }
class profile::platform::baseline::debian::zfs::snapshotter::sanoid (
  Enum['present', 'disabled', 'absent'] $ensure,
  Hash[String[1], Hash[String[1], Integer[0]]] $templates,
  Hash[String[1], Struct[{
    'template'  => String[1],
    'snap'      => Boolean,
    'clean'     => Boolean,
    'recursive' => Boolean,
    'overrides' => Hash[String[1], Integer[0]],
  }]] $datasets,
  Integer[1] $frequent_period = 15,
) {
  # Hiera retention keys that sanoid names differently
  $keymap = { 'frequent' => 'frequently' }

  if $ensure == 'absent' {
    service { 'sanoid.timer':
      ensure => stopped,
      enable => false,
    }
    -> file { ['/etc/sanoid/sanoid.conf', '/etc/sanoid']:
      ensure => absent,
    }
    -> package { 'sanoid': ensure => purged }
  } else {
    package { 'sanoid': ensure => installed }
    -> file { '/etc/sanoid/':
      ensure => directory,
      mode   => '0755',
    }
    -> file { '/etc/sanoid/sanoid.conf':
      ensure  => file,
      mode    => '0644',
      content => epp('profile/sanoid.conf.epp', {
        templates       => $templates,
        datasets        => $datasets,
        keymap          => $keymap,
        frequent_period => $frequent_period,
      }),
    }
    -> service { 'sanoid.timer':
      ensure => $ensure ? { 'present' => running, default => stopped },
      enable => $ensure == 'present',
    }
  }
}
