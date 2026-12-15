# @summary Sync Humax PVR recordings to the NAS with humax-sync, run by a systemd timer
#
# The script itself is installed by profile::app::scripts.
# Output goes to the journal:
#   journalctl -u humax-sync
#
# @param ensure
#   'present' installs the service and timer. 'absent' stops and disables
#   the timer and removes both units. The script is left in place.
# @param user
#   Account the sync runs as.
# @param supplementary_groups
#   Extra groups for the service. 'render' gives access to /dev/dri/renderD128.
# @param script
#   Full path of the script.
# @param first_run_delay
#   Delay after the timer starts before the first run.
# @param interval
#   Delay between the end of one run and the start of the next.
class profile::app::humax_sync (
  Enum['present', 'absent'] $ensure               = 'present',
  String                    $user                 = 'media',
  Array[String]             $supplementary_groups = ['render'],
  Stdlib::Absolutepath      $script               = '/opt/scripts/bin/humax-sync',
  String                    $first_run_delay      = '5min',
  String                    $interval             = '30min',
) {
# TODO add support for etc/default/humax-scan
  $bindir = '/usr/local/bin'
  $file_ensure = $ensure ? {
    'present' => 'file',
    default   => 'absent',
  }

  file { "${script}":
    ensure => $file_ensure,
    source => 'puppet:///modules/profile/humax/humax-sync',
    mode   => '0555',
  }

  file { "${bindir}/humax-name":
    ensure => $file_ensure,
    source => 'puppet:///modules/profile/humax/humax-scan',
    mode   => '0555',
  }

  $service_overrides = {
    'Nice'              => 10,
    'IOSchedulingClass' => 'idle',
    'TimeoutStopSec'    => 30,
    'ExecCondition'     => "/bin/sh -c '[ \"$(date +%%H)\" -lt 18 ]'",
  } + if $supplementary_groups.empty {
    {}
  } else {
    { 'SupplementaryGroups' => $supplementary_groups.join(' ') }
  }

  systemd::timer_wrapper { 'humax-sync':
    ensure                 => $ensure,
    command                => $script,
    user                   => $user,
    on_active_sec          => $first_run_delay,
    on_unit_inactive_sec   => $interval,
    service_overrides      => $service_overrides,
    service_unit_overrides => {
      'Description'         => 'Sync Humax recordings to the NAS',
      'ConditionPathExists' => $script,
      'Wants'               => ['network-online.target'],
      'After'               => ['network-online.target', 'remote-fs.target'],
    },
    timer_overrides        => { 'AccuracySec' => '1min', },
    timer_unit_overrides   => { 'Description' => 'Run humax-sync regularly', },
    require                => File["${script}", "${bindir}/humax-name"],
  }
}
