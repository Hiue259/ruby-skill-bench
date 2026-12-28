# frozen_string_literal: true

require 'test_helper'
require 'open3'
require 'tmpdir'

module SkillBench
  class ReactAgent
    class ToolExecutorTest < Minitest::Test
      def test_a_read_file_with_bytes_that_are_not_utf8_can_be_sent
        Dir.mktmpdir do |dir|
          File.binwrite(File.join(dir, 'blob'), "caf\xE9 \xFF\x00".b)

          content = execute('read_file', { path: 'blob' }, dir)

          assert_equal "caf\u{FFFD} \u{FFFD}\u0000", content
          assert_includes JSON.generate(content: content), 'caf'
        end
      end

      def test_command_output_with_bytes_that_are_not_utf8_can_be_sent
        Dir.mktmpdir do |dir|
          File.binwrite(File.join(dir, 'blob'), "caf\xE9".b)
          SkillBench::Config.stubs(:allowed_commands).returns(['cat'])
          SkillBench::Config.stubs(:allow_host_execution).returns(true)

          content = execute('run_command', { command: 'cat blob' }, dir)

          assert_predicate content, :valid_encoding?
          assert_equal Encoding::UTF_8, content.encoding
          assert_includes content, "caf\u{FFFD}"
        end
      end

      def test_valid_utf8_is_unchanged_without_a_utf8_locale
        Dir.mktmpdir do |dir|
          File.write(File.join(dir, 'notes'), "naïve ✓\n")
          script = <<~RUBY
            require 'skill_bench/agent/react_agent/tool_executor'
            call = { 'id' => '1', 'function' => { 'name' => 'read_file', 'arguments' => '{"path":"notes"}' } }
            $stdout.binmode.write(SkillBench::Agent::ReactAgent::ToolExecutor.call([call], ARGV[0]).first[:content])
          RUBY
          lib = File.expand_path('../../../lib', __dir__)

          output, status = Open3.capture2({ 'LANG' => 'C', 'LC_ALL' => 'C' }, RbConfig.ruby, '-I', lib, '-e', script, dir, binmode: true)

          assert_predicate status, :success?
          assert_equal "naïve ✓\n".b, output.b
        end
      end

      def test_call_executes_tools_and_returns_messages
        tool_calls = [
          { 'id' => 'call_1', 'function' => { 'name' => 'read_file', 'arguments' => '{"path":"test.txt"}' } }
        ]

        Tools.expects(:execute).with('read_file', '{"path":"test.txt"}', Dir.pwd, nil).returns('file content')

        result = Agent::ReactAgent::ToolExecutor.call(tool_calls, Dir.pwd)

        assert_equal 1, result.length
        assert_equal 'tool', result.first[:role]
        assert_equal 'call_1', result.first[:tool_call_id]
        assert_equal 'file content', result.first[:content]
      end

      def test_call_returns_tool_error_message_when_tool_fails
        tool_calls = [
          { 'id' => 'call_1', 'function' => { 'name' => 'read_file', 'arguments' => '{"path":"/absolute"}' } }
        ]

        Tools.expects(:execute).raises(StandardError, 'Absolute paths are not allowed')

        result = Agent::ReactAgent::ToolExecutor.call(tool_calls, Dir.pwd)

        assert_kind_of Array, result, "Expected Array, got #{result.class}"
        assert_equal 1, result.length
        assert_equal 'tool', result.first[:role]
        assert_equal 'call_1', result.first[:tool_call_id]
        assert_includes result.first[:content], 'Absolute paths are not allowed'
      end

      def test_call_returns_tool_error_message_when_function_name_missing
        tool_calls = [
          { 'id' => 'call_1', 'function' => {} }
        ]

        result = Agent::ReactAgent::ToolExecutor.call(tool_calls, Dir.pwd)

        assert_kind_of Array, result, "Expected Array, got #{result.class}"
        assert_equal 1, result.length
        assert_equal 'tool', result.first[:role]
        assert_includes result.first[:content], 'Missing function name'
      end

      def test_call_returns_all_results_when_multiple_tools_one_fails
        tool_calls = [
          { 'id' => 'call_1', 'function' => { 'name' => 'read_file', 'arguments' => '{"path":"good.txt"}' } },
          { 'id' => 'call_2', 'function' => { 'name' => 'read_file', 'arguments' => '{"path":"/bad"}' } }
        ]

        Tools.expects(:execute).with('read_file', '{"path":"good.txt"}', Dir.pwd, nil).returns('good content')
        Tools.expects(:execute).with('read_file', '{"path":"/bad"}', Dir.pwd, nil).raises(StandardError, 'bad path')

        result = Agent::ReactAgent::ToolExecutor.call(tool_calls, Dir.pwd)

        assert_kind_of Array, result, "Expected Array, got #{result.class}"
        assert_equal 2, result.length

        assert_equal 'tool', result[0][:role]
        assert_equal 'good content', result[0][:content]

        assert_equal 'tool', result[1][:role]
        assert_includes result[1][:content], 'bad path'
      end

      private

      def execute(name, arguments, dir)
        call = { 'id' => '1', 'function' => { 'name' => name, 'arguments' => JSON.generate(arguments) } }
        Agent::ReactAgent::ToolExecutor.call([call], dir).first[:content]
      end
    end
  end
end
