require 'spec_helper'
require 'json'
require 'open3'

describe 'role::main_server' do
  on_supported_os.each do |os, os_facts|
    next unless os_facts[:osfamily] == 'Debian'

    context "on #{os}" do
      # add these two lines in a single test block to enable puppet and hiera debug mode
      # Puppet::Util::Log.level = :debug
      # Puppet::Util::Log.newdestination(:console)

      let(:facts) do
        os_facts.merge(
          has_refind: true,
          has_zfsbootmenu: true,
        )
      end
      let(:trusted_facts) { { 'pp_role' => 'main_server' } }
      let(:node) { 'unittest.theclarkhome.com' }
      before do
        token_path = '/etc/puppetlabs/puppet/bws_access_token'
        executable = '/usr/local/bin/bws'
        allow(File).to receive(:file?).and_call_original
        allow(File).to receive(:readable?).and_call_original
        allow(File).to receive(:executable?).and_call_original
        allow(File).to receive(:read).and_call_original
        allow(File).to receive(:file?).with(token_path).and_return(true)
        allow(File).to receive(:readable?).with(token_path).and_return(true)
        allow(File).to receive(:executable?).with(executable).and_return(true)
        allow(File).to receive(:read).with(token_path).and_return("test-token\n")
        allow(Open3).to receive(:capture3).and_return([
          { 'value' => "PLEX_TOKEN: test-plex-token\nSONARR__AUTH__API_KEY: test-sonarr-key" }.to_json,
          '',
          instance_double(Process::Status, success?: true),
        ])
      end
      let(:pre_condition) do
        <<-PUPPET
          # Mock the PuppetDB function
          function puppetdb_query($string) {
            return [{ title => "fqdn", value => "certname.example.com" }]
          }

          # Inject the parameter at the profile level
          class { 'profile::app::cloudflared':
            tunnel_token => 'mocked_fake_token_string_for_role_testing',
          }
        PUPPET
      end

      # Comment out to display all available resources easily
      # it { pp catalogue.resources }

      it { is_expected.to compile.with_all_deps }
    end
  end
end
