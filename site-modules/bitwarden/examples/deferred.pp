# OpenVox 8 resolves this when the consuming resource is applied. Keep deferred
# preprocessing disabled and order consumers after both prerequisites below.
include profile::openvox::agent

# for a secert as a key/value pair:
$api_token = Deferred('bitwarden::secret', ['00000000-0000-0000-0000-000000000000', 'key_value'])
# or for a secret as plain text
$api_token = Deferred('bitwarden::secret', ['00000000-0000-0000-0000-000000000000'])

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
