# frozen_string_literal: true

require 'test_helper'
require 'json'

module SkillBench
  module Tools
    # A command setting with a wrong type must refuse commands, never loosen a check.
    class RunCommandSettingsTest < Minitest::Test
      def setup
        SkillBench::Config.reset
        SkillBench::Config.allowed_commands = %w[echo]
      end

      def teardown
        SkillBench::Config.reset
      end

      def test_host_execution_needs_boolean_true
        Open3.expects(:popen3).never

        ['false', 'true', '', 1, {}, []].each do |value|
          SkillBench::Config.allow_host_execution = value

          assert_match(/allow_host_execution/, run_echo, "value #{value.inspect}")
        end
      end

      def test_project_string_overrides_home_true
        Open3.expects(:popen3).never

        with_home_and_project({ allow_host_execution: true, allowed_commands: %w[echo] }, { allow_host_execution: 'false' }) do
          assert_match(/allow_host_execution/, run_echo)
        end
      end

      def test_allowed_commands_must_be_an_array
        Open3.expects(:popen3).never
        SkillBench::Config.allow_host_execution = true

        ['echo_wrapper', 'echo', true, 5, { 'echo' => true }].each do |value|
          SkillBench::Config.allowed_commands = value

          assert_match(/'allowed_commands' must be an array/, run_echo, "value #{value.inspect}")
        end
      end

      def test_malformed_constraints_refuse
        Open3.expects(:popen3).never
        SkillBench::Config.allow_host_execution = true

        [false, true, '', 'echo -n', 5, [], [['echo']], { 'echo' => '-n' }, { 'echo' => '' }, { 'rake' => false },
         { 'echo' => [['-n']] }, { 'echo' => [{ 'flag' => '-n' }] }].each do |value|
          SkillBench::Config.command_argument_constraints = value

          assert_match(/'command_argument_constraints' must be an object of arrays/, run_echo, "value #{value.inspect}")
        end
      end

      def test_invalid_time_limit_refuses
        Open3.expects(:popen3).never
        SkillBench::Config.allow_host_execution = true

        ['30', 0, -1, true, false, [], {}].each do |value|
          SkillBench::Config.max_execution_time = value

          assert_match(/'max_execution_time' must be a positive number/, run_echo, "value #{value.inspect}")
        end
      end

      private

      def run_echo
        Dir.mktmpdir { |dir| RunCommand.call('echo -n hi', Pathname.new(dir)) }
      end

      def with_home_and_project(home_config, project_config)
        Dir.mktmpdir do |home|
          Dir.mktmpdir do |project|
            File.write(File.join(home, Config::CONFIG_FILENAME), home_config.to_json)
            File.write(File.join(project, Config::CONFIG_FILENAME), project_config.to_json)
            Dir.stubs(:home).returns(home)
            Dir.chdir(project) do
              capture_io { SkillBench::Config.reset }
              yield
            end
          end
        end
      end
    end
  end
end
