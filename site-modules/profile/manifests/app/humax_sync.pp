# @summary Sync Humax PVR recordings to the NAS, mounted on demand over NFS
#
# Installs:
#   * a systemd mount and automount for the Humax NFS export (mounted on first
#     access, released when idle)
#   * humax-watch, run by a 2-minute timer: starts a sync when the Humax appears
#     and lazily unmounts the share when it disappears
#   * humax-sync, run by a systemd timer: copies and tidies recordings. It is
#     skipped quietly when the Humax is unreachable or after 18:00
#
# The humax-sync script itself is installed here from the profile module. Output
# goes to the journal:
#   journalctl -u humax-sync
#
# @example Use with defaults
#   include profile::app::humax_sync
#
# @param ensure
#   'present' installs the mount, watcher, service and timers. 'absent' stops
#   and disables them and removes the units and scripts.
# @param user
#   Account the sync runs as.
# @param supplementary_groups
#   Extra groups for the sync service. 'render' gives access to
#   /dev/dri/renderD128 for GPU transcoding.
# @param script
#   Full path of the humax-sync script.
# @param first_run_delay
#   Delay after the sync timer starts before the first run.
# @param humax_host
#   Hostname of the Humax PVR. Used for the NFS mount and the reachability checks.
# @param humax_export
#   Path exported by the Humax over NFS.
# @param humax_mount
#   Local mount point. The systemd mount unit names are derived from this path,
#   so it must not contain '-' or other characters that systemd escapes.
class profile::app::humax_sync (
  Enum['present', 'absent'] $ensure               = 'present',
  String                    $user                 = 'media',
  Array[String]             $supplementary_groups = ['render'],
  Stdlib::Absolutepath      $script               = '/usr/local/bin/humax-sync',
  String                    $first_run_delay      = '5min',
  String                    $humax_host           = 'humax.theclarkhome.com',
  String                    $humax_export         = '/mnt/hd2',
  Stdlib::Absolutepath      $humax_mount          = "/nfs/${humax_host}",
) {
  $bindir      = '/usr/local/bin'
  $present     = $ensure == 'present'
  $file_ensure = $present ? { true => 'file', default => 'absent' }

  stdlib::ensure_packages(['nfs-common', 'netcat-openbsd'])

  # Unit names must match the path: /nfs/humax.theclarkhome.com -> nfs-humax.theclarkhome.com
  $unit = regsubst(regsubst($humax_mount, '^/', ''), '/', '-', 'G')

  # TODO clean up use of $script.  Does it need to be a parameter when
  # it is installed by pupppet?

  # Install commands
  $cmds = ['humax-sync', 'humax-name', 'humax-scan']
  $cmds.each |String[1] $cmd| {
    file { "${bindir}/${cmd}":
      ensure       => file,
      owner        => 'root',
      group        => 'root',
      mode         => '0555',
      source       => "puppet:///modules/profile/humax/${cmd}",
      validate_cmd => '/usr/bin/bash -n %',  # refuse to deploy a file with syntax errors
    }
  }

  file { '/etc/default/humax-sync':
    ensure => file,
    owner  => $user,
    group  => 'adm',
    mode   => '0600',
  }

  $plex_secret_id = '5c97dcad-3cda-4e34-b3c3-b52a00ff84c1'
  $sonarr_secret_id = '74ed3c08-93b7-46f0-bc1f-b35f01063595'
  shellvar {
    default:
      ensure  => present,
      quote   => double,
      target  => '/etc/default/humax-sync',
      require => File['/etc/default/humax-sync', '/etc/puppetlabs/puppet/bws_access_token'],
      ;
    'PLEX_TOKEN':
      value => Deferred('bitwarden::secret', [$plex_secret_id]),
      ;
    'PLEX_URL':
      value => 'http://plex.theclarkhome.com:32400',
      ;
    'SONARR_URL':
      value => 'https://sonarr.theclarkhome.com',
      ;
    'SONARR_ROOT_FOLDER':
      value => '/data/humax/TV',
      ;
    'SONARR_API_KEY':
      value => Deferred('bitwarden::secret', [$sonarr_secret_id, 'key_value', 'SONARR__AUTH__API_KEY']),
      ;
  }

  # ---- Mount: on demand, released when idle ---------------------------------
  # Not enabled or started: the automount triggers it.
  systemd::unit_file { "${unit}.mount":
    ensure  => $ensure,
    content => @("EOT"),
      [Unit]
      Description=Humax PVR NFS

      [Mount]
      What=${humax_host}:${humax_export}
      Where=${humax_mount}
      Type=nfs
      Options=rw,vers=3,proto=tcp,nolock,soft,timeo=100,retrans=2,noatime,nosuid,nodev,noexec
      TimeoutSec=15
      | EOT
    require => Package['nfs-common'],
  }

  systemd::unit_file { "${unit}.automount":
    ensure  => $ensure,
    enable  => $present,
    active  => $present,
    content => @("EOT"),
      [Unit]
      Description=Humax PVR NFS automount

      [Automount]
      Where=${humax_mount}
      TimeoutIdleSec=120

      [Install]
      WantedBy=multi-user.target
      | EOT
    require => Systemd::Unit_file["${unit}.mount"],
  }

  # ---- Power-on detection: start a sync when the Humax appears ---------------
  # Usage: humax-watch HOST MOUNT   (no quotes on EOT = no Puppet interpolation)
  file { "${bindir}/humax-watch":
    ensure  => $file_ensure,
    mode    => '0555',
    content => @(EOT),
      #!/bin/bash
      # Start a sync when the Humax appears; clean up the mount when it vanishes.
      host=$1 mount=$2
      stamp=/run/humax-up
      if nc -z -w3 "$host" 2049; then
        if [[ ! -f $stamp ]]; then
          touch "$stamp"
          systemctl start --no-block humax-sync.service
        fi
      else
        rm -f "$stamp"
        findmnt -n -t nfs "$mount" >/dev/null && umount -l "$mount"
      fi
      exit 0
      | EOT
  }

  systemd::timer_wrapper { 'humax-watch':
    ensure                 => $ensure,
    command                => "${bindir}/humax-watch ${humax_host} ${humax_mount}",
    user                   => 'root',
    on_active_sec          => '1min',
    on_unit_inactive_sec   => '2min',
    service_unit_overrides => { 'Description' => 'Detect Humax power-on and trigger humax-sync' },
    timer_unit_overrides   => { 'Description' => 'Poll for the Humax PVR' },
    require                => [File["${bindir}/humax-watch"], Systemd::Unit_file["${unit}.automount"]],
  }

  # ---- The sync itself ------------------------------------------------------
  $service_overrides = {
    'Nice'              => 10,
    'IOSchedulingClass' => 'idle',
    'TimeoutStopSec'    => 30,
    'ExecCondition'     => [
      "/bin/sh -c '[ \"$(date +%%H)\" -lt 18 ]'",
      "/usr/bin/nc -z -w3 ${humax_host} 2049",
    ],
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
    on_calendar            => '*-*-* 00..17:00,30:00',
    service_overrides      => $service_overrides,
    service_unit_overrides => {
      'Description'         => 'Sync Humax recordings to the NAS',
      'ConditionPathExists' => $script,
      'Wants'               => ['network-online.target'],
      'After'               => ['network-online.target'],
    },
    timer_overrides        => { 'AccuracySec' => '1min' },
    timer_unit_overrides   => { 'Description' => 'Run humax-sync regularly' },
    require                => File[$script, "${bindir}/humax-name"],
  }
}
