#
#
class profile::app::transcoder {
  $codedir = '/opt'
  $scriptdir = "${codedir}/scripts"

  include profile::app::git
  include profile::app::scripts
  include profile::app::sickbeard_automator
  include profile::app::humax_sync

  stdlib::ensure_packages (['nfs-common'], { ensure => present })

  $bindir = '/usr/local/bin'
  file { "${bindir}/humax-scan":
    ensure => file,
    source => 'puppet:///modules/profile/humax/humax-scan',
    mode   => '0555',
  }

  #setup systemd entry
  systemd::unit_file { 'humax-scan.service':
    enable  => true,
    active  => true,
    content => @("EOT"),
                [Unit]
                Description=Scan for presence of Humax PVR and notify plex
                After=multi-user.target

                [Service]
                Restart=on-failure
                RestartSec=5
                Type=simple
                ExecStart=${bindir}/bin/humax-scan
                TimeoutStopSec=20
                StartLimitInterval=60s
                StartLimitBurst=3

                [Install]
                WantedBy=multi-user.target
                | EOT
  }
}
