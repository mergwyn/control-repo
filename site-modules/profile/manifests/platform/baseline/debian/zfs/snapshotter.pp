# @summary Selects the ZFS snapshotter; unselected snapshotters are disabled or removed.
#
# @param type
#   Snapshotter in use: 'sanoid', or 'none' to remove it.
# @param standby
#   Placeholder for staging a future snapshotter cutover. Listing 'sanoid'
#   here installs it with the timer stopped.
# @param templates
#   Named retention templates. Keys are retention settings, for example hourly or daily.
# @param datasets
#   ZFS datasets to manage. Listing a dataset enables snapshots for it. Optional keys:
#   `template` (default 'default'), `snap` (default true), `clean` (default true),
#   `recursive` (default true). Any retention key overrides the template value.
#
# @example Hiera data (deep merged)
#   profile::platform::baseline::debian::zfs::snapshotter::datasets:
#     rpool/home:
#       monthly: 12
class profile::platform::baseline::debian::zfs::snapshotter (
  Hash[String[1], Hash[String[1], Integer[0]]] $templates,
  Hash[String[1], Struct[{
    Optional['template']  => String[1],
    Optional['snap']      => Boolean,
    Optional['clean']     => Boolean,
    Optional['recursive'] => Boolean,
    Optional['frequent']  => Integer[0],
    Optional['hourly']    => Integer[0],
    Optional['daily']     => Integer[0],
    Optional['weekly']    => Integer[0],
    Optional['monthly']   => Integer[0],
    Optional['yearly']    => Integer[0],
  }]] $datasets,
  Enum['sanoid', 'none'] $type    = 'sanoid',
  Array[Enum['sanoid']]  $standby = [],  # This is just a placeholder for the future.
) {
  if $type in $standby {
    fail("snapshotter type '${type}' cannot also be in standby")
  }

  $control = ['template', 'snap', 'clean', 'recursive']

  $effective = $datasets.map |String $ds, Hash $cfg| {
    $tmpl = $cfg['template'].lest || { 'default' }
    unless $tmpl in $templates {
      fail("${ds}: unknown snapshot template '${tmpl}'")
    }
    [$ds, {
      'template'  => $tmpl,
      'snap'      => $cfg['snap'].lest || { true },
      'clean'     => $cfg['clean'].lest || { true },
      'recursive' => $cfg['recursive'].lest || { true },
      'overrides' => $cfg.filter |$k, $v| { !($k in $control) },
    }]
  }.convert_to(Hash)

  $sanoid_state = $type ? {
    'sanoid' => 'present',
    default  => 'sanoid' in $standby ? { true => 'disabled', default => 'absent' },
  }

  $apt_hook = $type ? {
    'sanoid' => 'DPkg::Pre-Invoke {"if [ -x /usr/sbin/sanoid ]; then /usr/sbin/sanoid --take-snapshots || true; fi"};',
    default  => undef,
  }

  file { '/etc/apt/apt.conf.d/80-zfs-snapshot':
    ensure  => $apt_hook ? { undef => absent, default => file },
    content => "${apt_hook}\n",
    mode    => '0644',
  }

  class { 'profile::platform::baseline::debian::zfs::snapshotter::sanoid':
    ensure    => $sanoid_state,
    templates => $templates,
    datasets  => $effective,
  }
}
