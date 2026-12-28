# frozen_string_literal: true

require 'test_helper'
require 'tmpdir'

module SkillBench
  module Tools
    # Tests for the SkillBench::Tools::Tools::Dispatcher
    class DispatcherTest < Minitest::Test
      def test_execute_read_file
        SkillBench::Tools::ReadFile.expects(:call).with('test.txt', anything).returns('file content')
        result = Dispatcher.call('read_file', '{"path":"test.txt"}', Dir.pwd, nil)

        assert_equal 'file content', result
      end

      def test_execute_write_file
        SkillBench::Tools::WriteFile.expects(:call).with('new_file.txt', 'New text', anything).returns('success')
        result = Dispatcher.call('write_file', '{"path":"new_file.txt", "content":"New text"}', Dir.pwd, nil)

        assert_equal 'success', result
      end

      def test_execute_run_command
        SkillBench::Tools::RunCommand.expects(:call).with('echo test', anything, nil).returns('command output')
        result = Dispatcher.call('run_command', '{"command":"echo test"}', Dir.pwd, nil)

        assert_equal 'command output', result
      end

      BAD_WRITES = {
        'truncated JSON' => '{"path": "a.rb", "content": "x',
        'unquoted keys' => '{path: "a.rb", content: "x"}',
        'empty arguments' => '',
        'no arguments' => nil,
        'an array' => '["path", "content"]',
        'a string' => '"path"',
        'no content' => '{"path": "a.rb"}',
        'no path' => '{"content": "x"}',
        'null content' => '{"path": "a.rb", "content": null}',
        'numeric content' => '{"path": "a.rb", "content": 1}'
      }.freeze

      def test_bad_write_arguments_return_an_error_and_write_nothing
        BAD_WRITES.each do |name, arguments|
          Dir.mktmpdir do |dir|
            result = Dispatcher.call('write_file', arguments, dir)

            assert_match(/\AError: Invalid arguments\. .+/, result, name)
            assert_empty Dir.children(dir), name
          end
        end
      end

      def test_empty_content_writes_an_empty_file
        Dir.mktmpdir do |dir|
          result = Dispatcher.call('write_file', '{"path": "a.rb", "content": ""}', dir)

          assert_equal 'Successfully wrote to a.rb', result
          assert_equal 0, File.size(File.join(dir, 'a.rb'))
        end
      end

      def test_a_command_that_is_not_a_string_is_an_error
        result = Dispatcher.call('run_command', '{"command": ["ls"]}', Dir.pwd)

        assert_equal "Error: Invalid arguments. 'command' must be a string.", result
      end

      def test_execute_unknown_tool
        error = assert_raises(StandardError) do
          Dispatcher.call('unknown', '{}', Dir.pwd)
        end
        assert_match(/Unknown tool/, error.message)
      end

      def test_execute_rescues_standard_error
        SkillBench::Tools::ReadFile.expects(:call).raises(StandardError, 'Oops')
        error = assert_raises(StandardError) do
          Dispatcher.call('read_file', '{"path":"test.txt"}', Dir.pwd, nil)
        end
        assert_equal 'Oops', error.message
      end
    end
  end
end
