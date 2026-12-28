# frozen_string_literal: true

require 'test_helper'
require 'rubygems/package'

module SkillBench
  class PackageVerifierTest < Minitest::Test
    def test_returns_success_envelope_when_package_contains_required_files
      files = { 'README.md' => '# Read me', 'LICENSE' => 'MIT', 'lib/runner.rb' => '' }
      with_package(files) do |path|
        result = PackageVerifier.call(package_path: path, required_files: %w[README.md LICENSE])

        assert result[:success]
        assert_equal({ missing_files: [], packaged_files: files.keys.sort }, result[:response])
      end
    end

    def test_returns_failure_envelope_when_package_omits_required_files
      with_package('README.md' => '# Read me') do |path|
        result = PackageVerifier.call(package_path: path, required_files: %w[README.md LICENSE])

        refute result[:success]
        assert_equal({ error: { message: 'Missing packaged files: LICENSE' } }, result[:response])
      end
    end

    def test_reports_relative_links_missing_from_the_built_gem
      with_package('README.md' => '[Missing](CONTRIBUTING.md)', 'docs/a.md' => '[Missing elsewhere](../examples/demo.md)') do |path|
        result = PackageVerifier.call(package_path: path, required_files: ['README.md'])

        refute result[:success]
        assert_includes result[:response][:error][:message], 'README.md: CONTRIBUTING.md'
        assert_includes result[:response][:error][:message], 'docs/a.md: ../examples/demo.md'
      end
    end

    def test_accepts_packaged_relative_links_external_links_and_fragment_links
      readme = <<~MD
        [Guide](docs/a.md#start)
        [External](https://example.org/elsewhere.md)
        [Anchor](#heading)
        [Escaped path](docs/space%20name.md)
        [Directory](docs/)
        [Mail](mailto:help@example.org)
        Inline code: `[Illustration](missing.md)`
        [Reference][guide]

        [guide]: docs/a.md

        ```markdown
        [Illustrative link](not-packaged.md)
        ```
      MD
      files = { 'README.md' => readme, 'docs/a.md' => '[Back](../README.md)', 'docs/space name.md' => '# A file with spaces' }
      with_package(files) do |path|
        result = PackageVerifier.call(package_path: path, required_files: ['README.md'])

        assert result[:success]
      end
    end

    def test_reports_missing_reference_and_image_targets
      with_package('README.md' => "[Guide][guide]\n[guide]: missing.md\n![Image](missing.svg)") do |path|
        result = PackageVerifier.call(package_path: path, required_files: ['README.md'])

        refute result[:success]
        assert_includes result[:response][:error][:message], 'README.md: missing.md'
        assert_includes result[:response][:error][:message], 'README.md: missing.svg'
      end
    end

    private

    def with_package(files)
      Dir.mktmpdir do |dir|
        Dir.chdir(dir) do
          files.each do |name, contents|
            FileUtils.mkdir_p(File.dirname(name))
            File.write(name, contents)
          end
          spec = Gem::Specification.new do |gem|
            gem.name = 'test-package'
            gem.version = '0.1.0'
            gem.summary = 'Test package'
            gem.authors = ['Tester']
            gem.files = files.keys
          end
          path = Gem::Package.build(spec, true)
          yield path
        end
      end
    end
  end
end
