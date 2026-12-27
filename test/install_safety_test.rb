# frozen_string_literal: true

require 'test_helper'
require 'open3'
require 'yaml'

module SkillBench
  # What users install: the GitHub Action, the CI examples and the gem's dependencies.
  class InstallSafetyTest < Minitest::Test
    ROOT = File.expand_path('..', __dir__)
    MAJOR = Gem::Version.new(SkillBench::VERSION).segments.first

    def test_the_action_installs_this_major_when_version_is_empty
      version = installed_version('')

      assert_match(/\A~> #{MAJOR}\.\d+\z/o, version)
      assert_equal '~> 2.2', version if MAJOR == 2
    end

    def test_the_action_passes_a_given_version_through
      assert_equal '2.2.1', installed_version('2.2.1')
    end

    def test_the_ci_examples_pin_this_major
      installs = Dir[File.join(ROOT, 'examples/ci/*.{md,yml}')].flat_map do |file|
        File.readlines(file, encoding: 'UTF-8').grep(/run: gem install ruby-skill-bench/)
      end

      refute_empty installs
      installs.each { |line| assert_match(/-v "~> #{MAJOR}\.\d+"/o, line) }
    end

    def test_json_2_and_3_are_both_allowed
      spec = Gem::Specification.load(File.join(ROOT, 'ruby-skill-bench.gemspec'))
      json = spec.runtime_dependencies.find { |dependency| dependency.name == 'json' }

      assert json.requirement.satisfied_by?(Gem::Version.new('2.21.2'))
      assert json.requirement.satisfied_by?(Gem::Version.new('3.3.1'))
      refute json.requirement.satisfied_by?(Gem::Version.new('2.21.1'))
      refute json.requirement.satisfied_by?(Gem::Version.new('4.0.0'))
    end

    private

    # Runs the action's install step with a stand-in `gem` that prints its arguments.
    def installed_version(input)
      steps = YAML.safe_load_file(File.join(ROOT, 'action.yml')).dig('runs', 'steps')
      script = steps.find { |step| step['name'] == 'Install ruby-skill-bench' }.fetch('run')
      output, status = Open3.capture2e({ 'GEM_VERSION' => input }, 'bash', '-c', %(gem() { printf '%s\\n' "$@"; }\n#{script}))
      assert_predicate status, :success?, output

      arguments = output.split("\n")
      assert_equal %w[install ruby-skill-bench --version], arguments[0, 3], output
      arguments[3]
    end
  end
end
