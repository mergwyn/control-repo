# @summary Sync Humax PVR recordings to the NAS with humax-sync, run by a systemd timer
#
# The script itself is installed by profile::app::scripts (into /opt/scripts/bin).
# This class only adds (or removes) the service and timer. Output goes to the journal:
#   journalctl -u humax-sync
#
# @param ensure
#   'present' installs the service and timer and starts the timer. 'absent' stops
#   and disables the timer and removes both units. The script is left in place.
# @param user
#   Account the sync runs as. It needs read access to the Humax NFS mount and
#   write access to the NAS path (DEST_DIR in the script).
# @param supplementary_groups
#   Extra groups for the service. 'render' gives access to /dev/dri/renderD128
#   for the VAAPI re-encode of interlaced recordings.
# @param script
#   Full path of the script.
# @param first_run_delay
#   Delay after the timer starts (boot or Puppet restart) before the first run.
# @param interval
#   Delay between the end of one run and the start of the next.
# @param environment
#   Settings passed to the script, e.g. { 'VIDEO_QUALITY' => '22' }.
class profile::app::humax_sync (
  Enum['present', 'absent'] $ensure               = 'present',
  String                    $user                 = 'media',
  Array[String]             $supplementary_groups = ['render'],
  Stdlib::Absolutepath      $script               = '/opt/scripts/bin/humax-sync',
  String                    $first_run_delay      = '5min',
  String                    $interval             = '30min',
  Hash[String, String]      $environment          = {},
) {
  if $ensure == 'present' {
    include profile::app::scripts

    $service_params = {
      'script'               => $script,
      'user'                 => $user,
      'supplementary_groups' => $supplementary_groups,
      'environment'          => $environment,
    }

    $timer_params = {
      'first_run_delay' => $first_run_delay,
      'interval'        => $interval,
    }

    $service_content = inline_epp(@(EOT), $service_params)
      <%- | String               $script,
            String               $user,
            Array[String]        $supplementary_groups,
            Hash[String, String] $environment
      | -%>
      # Managed by Puppet (profile::app::humax_sync)
      [Unit]
      Description=Sync Humax recordings to the NAS
      ConditionPathExists=<%= $script %>
      Wants=network-online.target
      After=network-online.target remote-fs.target

      [Service]
      Type=oneshot
      User=<%= $user %>
      <% unless $supplementary_groups.empty { -%>
      SupplementaryGroups=<%= $supplementary_groups.join(' ') %>
      <% } -%>
      <% $environment.each |$key, $value| { -%>
      Environment="<%= $key %>=<%= $value %>"
      <% } -%>
      ExecStart=<%= $script %>
      # Only proceed if the current hour is less than 18 (blocks 18:00 through 23:59)
      ExecCondition=/bin/sh -c '[ "$(date +%%H)" -lt 18 ]'
      Nice=10
      IOSchedulingClass=idle
      # The script traps SIGTERM, stops ffmpeg and removes the partial file.
      TimeoutStopSec=30
      | EOT

    $timer_content = inline_epp(@(EOT), $timer_params)
      <%- | String $first_run_delay,
            String $interval
      | -%>
      # Managed by Puppet (profile::app::humax_sync)
      [Unit]
      Description=Run humax-sync regularly

      [Timer]
      # First run after the timer starts (boot or restart), then a fixed gap after
      # each run ends. The script holds a lock, so runs never overlap.
      OnActiveSec=<%= $first_run_delay %>
      OnUnitInactiveSec=<%= $interval %>
      AccuracySec=1min

      [Install]
      WantedBy=timers.target
      | EOT

    # Not enabled: the timer starts it.
    systemd::unit_file { 'humax-sync.service':
      ensure  => present,
      content => $service_content,
      require => Class['profile::app::scripts'],
    }

    systemd::unit_file { 'humax-sync.timer':
      ensure  => present,
      content => $timer_content,
      enable  => true,
      active  => false,  # for testing onky
      require => Systemd::Unit_file['humax-sync.service'],
    }
  } else {
    # Stop and disable the timer first, then remove the timer and service units.
    # A run already in progress is not interrupted.
    systemd::unit_file { 'humax-sync.timer':
      ensure => absent,
      enable => false,
      active => false,
    }

    systemd::unit_file { 'humax-sync.service':
      ensure  => absent,
      require => Systemd::Unit_file['humax-sync.timer'],
    }
  }
}
