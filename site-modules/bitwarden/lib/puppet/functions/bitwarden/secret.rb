# frozen_string_literal: true

require 'json'
require 'open3'

# Retrieve a Bitwarden Secrets Manager secret on the agent.
# Consumers must order their resources after the BWS token file and BWS CLI
# installation so both are available when OpenVox 8 resolves the deferred call.
Puppet::Functions.create_function(:'bitwarden::secret') do
  dispatch :secret do
    param 'String', :secret_id
  end

  def secret(secret_id)
    token_path = '/etc/puppetlabs/puppet/bws_access_token'
    executable = '/usr/local/bin/bws'

    unless secret_id.match?(/\A[0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}\z/)
      raise Puppet::Error, 'Bitwarden secret ID must be a UUID'
    end

    unless File.file?(token_path) && File.readable?(token_path)
      raise Puppet::Error, "Bitwarden authentication token file is unavailable at #{token_path}"
    end

    unless File.executable?(executable)
      raise Puppet::Error, "Bitwarden CLI is unavailable or not executable at #{executable}"
    end

    token = File.read(token_path).strip
    raise Puppet::Error, 'Bitwarden authentication token file is empty' if token.empty?

    command = [
      executable,
      'secret', 'get', secret_id, '--output', 'json'
    ]
    stdout, _stderr, status = Open3.capture3({ 'BWS_ACCESS_TOKEN' => token }, *command)

    unless status.success?
      raise Puppet::Error, "Bitwarden CLI failed to retrieve secret (exit status #{status.exitstatus})"
    end

    begin
      value = JSON.parse(stdout).fetch('value')
    rescue JSON::ParserError, KeyError, TypeError
      raise Puppet::Error, 'Bitwarden CLI returned an invalid secret response'
    end

    unless value.is_a?(String)
      raise Puppet::Error, 'Bitwarden CLI returned a secret value that is not a string'
    end

    Puppet::Pops::Types::PSensitiveType::Sensitive.new(value)
  rescue Puppet::Error
    raise
  rescue StandardError
    # Never include exception text: subprocess and filesystem errors can carry
    # command output or sensitive data in their messages.
    raise Puppet::Error, 'Bitwarden secret retrieval failed'
  end
end
