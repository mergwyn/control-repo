# @summary
#   Expose OpenVox agent health metrics to Prometheus.
#
# @description
#   Parses the OpenVox last_run_summary.yaml file and writes Prometheus
#   metrics for consumption by the node_exporter textfile collector.
#
#   The metrics are updated periodically using a systemd timer.
# penvo
#
# @example
#   include profile::openvox::monitoring
#
class profile::openvox::monitoring {
  $summary_file = '/opt/puppetlabs/puppet/public/last_run_summary.yaml'
  $script       = '/usr/local/sbin/openvox-prometheus'
  $metrics_dir  = '/var/lib/node_exporter/textfile_collector'
  $metrics_file = "${metrics_dir}/openvox.prom"

  include profile::app::monitoring::node_exporter_textfile

  file { $script:
    ensure  => file,
    owner   => 'root',
    group   => 'root',
    mode    => '0755',
    content => epp('profile/openvox-prometheus.epp', {
      summary_file => $summary_file,
      metrics_file => $metrics_file,
    }),
    require => File[$metrics_dir],
  }

  systemd::timer_wrapper { 'openvox-prometheus':
    ensure             => present,
    command            => $script,
    user               => 'root',
    on_boot_sec        => '5min',
    on_unit_active_sec => '5min',
    service_overrides  => {
      'Type' => 'oneshot',
    },
    require            => File[$script],
  }
}
