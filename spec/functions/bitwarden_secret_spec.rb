require 'spec_helper'
require 'json'

RSpec.configure do |config|
  config.module_path = [
    File.expand_path('../../site-modules', __dir__),
    File.expand_path('../fixtures/modules', __dir__),
  ].join(File::PATH_SEPARATOR)
end

describe 'bitwarden::secret', type: :puppet_function do
  let(:token_path) { '/etc/puppetlabs/puppet/bws_access_token' }
  let(:executable) { '/usr/local/bin/bws' }
  let(:token) { 'test-token-value' }
  let(:secret_value) { 'test-secret-value' }
  let(:secret_id) { '00000000-0000-0000-0000-000000000000' }
  let(:success_status) { instance_double(Process::Status, success?: true) }

  before do
    allow(File).to receive(:file?).and_call_original
    allow(File).to receive(:readable?).and_call_original
    allow(File).to receive(:executable?).and_call_original
    allow(File).to receive(:read).and_call_original
    allow(File).to receive(:file?).with(token_path).and_return(true)
    allow(File).to receive(:readable?).with(token_path).and_return(true)
    allow(File).to receive(:executable?).with(executable).and_return(true)
    allow(File).to receive(:read).with(token_path).and_return("#{token}\n")
    allow(Open3).to receive(:capture3).and_return([{ 'value' => secret_value }.to_json, '', success_status])
  end

  it 'retrieves the secret and returns it as a Sensitive value' do
    sensitive = Puppet::Pops::Types::PSensitiveType::Sensitive.new(secret_value)

    is_expected.to run.with_params(secret_id).and_return(sensitive)
  end

  it 'parses key and value text into a Sensitive hash, preserving later colons' do
    allow(Open3).to receive(:capture3).and_return([
      { 'value' => '  api_key  :  first:second:third  ' }.to_json, '', success_status
    ])
    sensitive = Puppet::Pops::Types::PSensitiveType::Sensitive.new('api_key' => 'first:second:third')

    is_expected.to run.with_params(secret_id, 'key_value').and_return(sensitive)
  end

  it 'selects a requested key as a Sensitive string' do
    allow(Open3).to receive(:capture3).and_return([
      { 'value' => "PLEX_TOKEN:  plex:token:with:colons\nOTHER: value" }.to_json, '', success_status
    ])
    sensitive = Puppet::Pops::Types::PSensitiveType::Sensitive.new('plex:token:with:colons')

    is_expected.to run.with_params(secret_id, 'key_value', 'PLEX_TOKEN').and_return(sensitive)
  end

  it 'raises a sanitized error when key and value text has no colon' do
    allow(Open3).to receive(:capture3).and_return([
      { 'value' => "#{secret_value}-malformed-#{token}" }.to_json, '', success_status
    ])

    is_expected.to run.with_params(secret_id, 'key_value').and_raise_error(
      Puppet::Error,
      'Bitwarden secret contains a pair without a colon'
    )
  end

  it 'raises a sanitized error when key and value text has an empty key' do
    allow(Open3).to receive(:capture3).and_return([
      { 'value' => "  : #{secret_value}-#{token}" }.to_json, '', success_status
    ])

    is_expected.to run.with_params(secret_id, 'key_value').and_raise_error(
      Puppet::Error,
      'Bitwarden secret contains a pair with an empty key'
    )
  end

  it 'reports a missing requested key without exposing secret contents or credentials' do
    allow(Open3).to receive(:capture3).and_return([
      { 'value' => "AVAILABLE: #{secret_value}-#{token}" }.to_json, "stderr-#{token}", success_status
    ])

    is_expected.to run.with_params(secret_id, 'key_value', 'PLEX_TOKEN').and_raise_error(
      Puppet::Error,
      'Requested key was not found in the Bitwarden secret'
    )
  end

  it 'passes BWS the UUID as an argument and the token only in the child environment' do
    is_expected.to run.with_params(secret_id)

    expect(Open3).to have_received(:capture3).with(
      { 'BWS_ACCESS_TOKEN' => token },
      executable, 'secret', 'get', secret_id, '--output', 'json'
    )
  end

  it 'rejects an invalid UUID without invoking BWS' do
    is_expected.to run.with_params('--version').and_raise_error(
      Puppet::Error,
      'Bitwarden secret ID must be a UUID'
    )

    expect(Open3).not_to have_received(:capture3)
  end

  it 'reports a missing token file without exposing credentials' do
    allow(File).to receive(:file?).with(token_path).and_return(false)

    is_expected.to run.with_params(secret_id).and_raise_error(
      Puppet::Error,
      "Bitwarden authentication token file is unavailable at #{token_path}"
    )
  end

  it 'reports a missing BWS executable without exposing credentials' do
    allow(File).to receive(:executable?).with(executable).and_return(false)

    is_expected.to run.with_params(secret_id).and_raise_error(
      Puppet::Error,
      "Bitwarden CLI is unavailable or not executable at #{executable}"
    )
  end

  it 'does not expose stdout, stderr, the token, or secret values on a non-zero exit' do
    failed_status = instance_double(Process::Status, success?: false, exitstatus: 1)
    allow(Open3).to receive(:capture3).and_return([
      "stdout-#{secret_value}", "stderr-#{token}", failed_status
    ])

    is_expected.to run.with_params(secret_id).and_raise_error(
      Puppet::Error,
      'Bitwarden CLI failed to retrieve secret (exit status 1)'
    )
  end

  it 'sanitizes subprocess exceptions that contain credentials or secret output' do
    allow(Open3).to receive(:capture3).and_raise(
      IOError,
      "stdout-#{secret_value}; stderr-#{token}"
    )

    is_expected.to run.with_params(secret_id).and_raise_error(
      Puppet::Error,
      'Bitwarden secret retrieval failed'
    )
  end

  it 'does not expose malformed JSON or CLI output in errors' do
    allow(Open3).to receive(:capture3).and_return([
      "{\"value\":\"#{secret_value}\",", "stderr-#{token}", success_status
    ])

    is_expected.to run.with_params(secret_id).and_raise_error(
      Puppet::Error,
      'Bitwarden CLI returned an invalid secret response'
    )
  end

  it 'reports a missing value without exposing the response or credentials' do
    allow(Open3).to receive(:capture3).and_return([
      { 'key' => token, 'id' => secret_id }.to_json, '', success_status
    ])

    is_expected.to run.with_params(secret_id).and_raise_error(
      Puppet::Error,
      'Bitwarden CLI returned an invalid secret response'
    )
  end
end
