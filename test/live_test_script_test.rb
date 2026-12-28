# frozen_string_literal: true

require 'test_helper'
require 'open3'
require 'stringio'
require_relative '../scripts/live_test'

# The paid release check, run here against a stubbed API.
class LiveTestScriptTest < Minitest::Test
  URL = 'https://api.openai.com/v1/chat/completions'
  SCRIPT = File.expand_path('../scripts/live_test.rb', __dir__)

  def setup
    super
    @env = ENV.to_h
    @home = Dir.mktmpdir('live_test_home') # your ~/skill-bench.json must not steer these tests
    ENV['HOME'] = @home
    ENV['SKILL_BENCH_OPENAI_API_KEY'] = 'test-key'
    %w[SKILL_BENCH_OPENAI_MODEL SKILL_BENCH_OPENAI_BASE_URL OPENAI_BASE_URL SKILL_BENCH_CACHE].each { |name| ENV.delete(name) }
    SkillBench::Execution::Sandbox.any_instance.stubs(:docker_available?).returns(false)
  end

  def teardown
    ENV.replace(@env)
    SkillBench::Config.reset
    FileUtils.remove_entry(@home)
    super # webmock/minitest resets the recorded requests here
  end

  def test_it_does_nothing_unless_enabled
    output, status = Open3.capture2e({ 'SKILL_BENCH_LIVE_TEST' => nil }, RbConfig.ruby, SCRIPT)

    assert_predicate status, :success?, output
    assert_includes output, 'Skipped'
  end

  def test_passes_with_a_tool_call_and_two_judge_replies
    stub_api

    passed, output = run_live_test

    assert passed, "run failed:\n#{output}"
    assert_includes output, 'PASS'
  end

  def test_fails_when_a_reply_was_cut_at_the_token_limit
    stub_api(final_finish_reason: 'length')

    passed, output = run_live_test

    refute passed
    assert_includes output, 'finish_reason length'
  end

  def test_fails_when_a_reply_was_filtered
    stub_api(final_finish_reason: 'content_filter')

    passed, output = run_live_test

    refute passed
    assert_includes output, 'finish_reason content_filter'
  end

  def test_fails_without_a_tool_call
    stub_api(tool_call: false)

    passed, output = run_live_test

    refute passed
    assert_includes output, 'no agent reply had a tool call'
  end

  def test_makes_no_request_when_another_model_is_configured
    ENV['SKILL_BENCH_OPENAI_MODEL'] = 'gpt-4o'

    passed, output = run_live_test

    refute passed
    assert_includes output, 'gpt-4o'
    assert_not_requested :post, URL
  end

  def test_makes_no_request_when_another_endpoint_is_configured
    ENV['SKILL_BENCH_OPENAI_BASE_URL'] = 'https://proxy.example.com'

    passed, output = run_live_test

    refute passed
    assert_includes output, 'SKILL_BENCH_OPENAI_BASE_URL'
    refute_includes output, 'proxy.example.com'
    assert_not_requested :post, /chat/
  end

  def test_sends_nothing_when_the_home_config_moves_the_request_path
    config = { providers: { openai: { request_path: 'https://elsewhere.example.com/v1/chat/completions' } } }
    File.write(File.join(@home, 'skill-bench.json'), JSON.generate(config))
    stub_api

    passed, output = run_live_test

    refute passed
    assert_includes output, 'request_path'
    refute_includes output, 'elsewhere.example.com'
    assert_not_requested :post, /chat/
  end

  def test_fails_when_a_run_hits_the_step_limit
    stub_api(endless: true)

    passed, output = run_live_test

    refute passed
    assert_includes output, 'step limit'
  end

  def test_refuses_commands_on_the_host_whatever_the_home_config_says
    Dir.mktmpdir do |home|
      ENV['HOME'] = home
      File.write(File.join(home, 'skill-bench.json'), JSON.generate(allow_host_execution: true, allowed_commands: ['rspec']))
      stub_api(call: ['run_command', { command: 'ls' }])

      passed, output = run_live_test

      assert passed, "run failed:\n#{output}"
      assert_requested :post, URL, times: 2 do |request|
        request.body.include?("'allow_host_execution' is not enabled")
      end
    end
  end

  private

  def run_live_test
    out = StringIO.new
    passed = LiveTest.run(out: out)
    [passed, out.string]
  end

  def stub_api(tool_call: true, final_finish_reason: 'stop', endless: false, call: ['read_file', { path: 'order_processor.rb' }])
    stub_request(:post, URL).to_return do |request|
      body = JSON.parse(request.body)
      reply = if !body['tools']
                chat_reply({ role: 'assistant', content: judge_verdict }, 'stop')
              elsif endless || (tool_call && body['messages'].none? { |message| message['role'] == 'tool' })
                chat_reply(tool_call_message(*call), 'tool_calls')
              else
                chat_reply({ role: 'assistant', content: 'Done.' }, final_finish_reason)
              end
      { status: 200, body: JSON.generate(reply), headers: { 'Content-Type' => 'application/json' } }
    end
  end

  def chat_reply(message, finish_reason)
    { model: 'gpt-6-luna', choices: [{ finish_reason: finish_reason, message: message }],
      usage: { prompt_tokens: 10, completion_tokens: 5, total_tokens: 15 } }
  end

  def tool_call_message(name, arguments)
    function = { name: name, arguments: JSON.generate(arguments) }
    { role: 'assistant', content: nil, tool_calls: [{ id: 'call_1', type: 'function', function: function }] }
  end

  def judge_verdict
    maximums = { correctness: 30, skill_adherence: 25, code_quality: 20, test_coverage: 15, documentation: 10 }
    dimensions = maximums.transform_values { |max| { score: max, max_score: max, reasoning: 'ok' } }
    JSON.generate(dimensions: dimensions)
  end
end
