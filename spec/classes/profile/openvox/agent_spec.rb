require 'spec_helper'

describe 'profile::openvox::agent' do
  on_supported_os.each do |os, os_facts|
    next unless os_facts[:osfamily] == 'Debian'

    context "on #{os}" do
      let(:module_path) do
        [
          File.expand_path('../../../../site-modules', __dir__),
          File.expand_path('../../../fixtures/modules', __dir__),
        ].join(File::PATH_SEPARATOR)
      end
      let(:facts) { os_facts }
      let(:server_facts) { { 'serverversion' => '8.0.0' } }
      let(:trusted_facts) { { 'pp_role' => 'unittest' } }
      let(:hiera_config) { 'spec/hiera_bws.yaml' }
      let(:node) { 'unittest.theclarkhome.com' }
      let(:params) { {} }
      let(:pre_condition) { 'include profile::platform::baseline::debian::packages' }

      it do
        is_expected.to contain_file('/etc/puppetlabs/puppet/bws_access_token').with(
          ensure: 'file',
          owner: 'root',
          group: 'root',
          mode: '0600',
          show_diff: false
        )

        token = catalogue.resource('File', '/etc/puppetlabs/puppet/bws_access_token')[:content]
        expect(token).to eq('unit-test-token')
      end

      it { is_expected.to contain_class('profile::app::tools::bws') }
    end
  end
end
