# OpenVox 8 resolves this when the consuming resource is applied. Keep deferred
# preprocessing disabled and order consumers after both prerequisites below.
include profile::openvox::agent

# Select one value from a secret stored as key/value text:
$api_token = Deferred('bitwarden::secret', ['00000000-0000-0000-0000-000000000000', 'key_value', 'PLEX_TOKEN'])
# For a secret stored as plain text, use the one-argument form instead:
# $api_token = Deferred('bitwarden::secret', ['00000000-0000-0000-0000-000000000000'])

file { '/root/example-api-token':
  ensure    => file,
  owner     => 'root',
  group     => 'root',
  mode      => '0600',
  content   => $api_token,
  show_diff => false,
  require   => [
    File['/etc/puppetlabs/puppet/bws_access_token'],
    Class['profile::app::tools::bws'],
  ],
}
