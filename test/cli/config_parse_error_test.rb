# frozen_string_literal: true

require 'test_helper'
require 'open3'
require 'rbconfig'

module SkillBench
  module Cli
    # A broken skill-bench.json must never reach the output: it can hold an API key.
    # Runs the real executable, because library logging is silent inside Minitest.
    class ConfigParseErrorTest < Minitest::Test
      ROOT = File.expand_path('../..', __dir__)
      # The unquoted value is what the JSON parser quotes back in its message.
      BROKEN_CONFIG = %({\n  "provider": "openai",\n  "config": { "api_key": FAKEVALUE0123456789 }\n}\n)

      COMMANDS = [
        %w[run a --skill one],
        %w[run --all --skill one],
        %w[compare a --skill one --variant-a one --variant-b two],
        %w[eval generate one],
        %w[validate]
      ].freeze

      def test_no_command_prints_the_broken_file
        in_project do |home|
          COMMANDS.each do |command|
            output = skill_bench(home, command)

            refute_includes output, 'FAKEVAL', "#{command.join(' ')}:\n#{output}"
            assert_includes output, 'skill-bench.json', command.join(' ')
            assert_match(/line 3, column \d+/, output, command.join(' '))
          end
        end
      end

      def test_a_broken_home_file_is_not_printed
        in_project do |home|
          File.write(File.join(home, 'skill-bench.json'), BROKEN_CONFIG)
          File.write('skill-bench.json', '{"provider": "mock"}')

          output = skill_bench(home, %w[validate])

          refute_includes output, 'FAKEVAL', output
        end
      end

      private

      def skill_bench(home, command)
        output, _status = Open3.capture2e({ 'HOME' => home }, RbConfig.ruby, '-I', File.join(ROOT, 'lib'),
                                          File.join(ROOT, 'bin', 'skill-bench'), *command)
        output
      end

      def in_project
        Dir.mktmpdir do |home|
          Dir.mktmpdir do |project|
            Dir.chdir(project) do
              FileUtils.mkdir_p(%w[evals/a skills/one skills/two])
              File.write('evals/a/task.md', 'Task')
              File.write('evals/a/criteria.json', '{}')
              File.write('skills/one/SKILL.md', 'One')
              File.write('skills/two/SKILL.md', 'Two')
              File.write('skill-bench.json', BROKEN_CONFIG)
              yield home
            end
          end
        end
      end
    end
  end
end
