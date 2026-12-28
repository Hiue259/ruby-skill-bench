# frozen_string_literal: true

# Release check of the default OpenAI model against the live API (paid, a few cents):
#
#   SKILL_BENCH_LIVE_TEST=1 bundle exec ruby scripts/live_test.rb
#
# It runs one bundled eval and needs SKILL_BENCH_OPENAI_API_KEY or OPENAI_API_KEY.
# The model may run `ls` and `cat`, in the sandbox only: start Docker first, or they are refused.

require 'fileutils'
require 'json'
require 'tmpdir'

$LOAD_PATH.unshift File.expand_path('../lib', __dir__)
require 'skill_bench'

# Runs one eval on the live model and checks what the library does not.
module LiveTest
  MODEL = 'gpt-6-luna'
  EVAL = 'refactor-process'
  ROOT = File.expand_path('..', __dir__)
  # The only address this check may send your key to.
  ENDPOINT = 'https://api.openai.com/v1/chat/completions'
  # A reply that ends like this is scored as a normal answer by the library (#209).
  BAD_FINISH_REASONS = %w[length content_filter].freeze

  # Checks and notes every request the clients send while {LiveTest.run} is running.
  module Recorder
    # @return [Faraday::Response] the response, unchanged
    def execute(connection, path, headers:, body:)
      LiveTest.check_destination!(connection, path)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      response = super
      LiveTest.record(body, response, Process.clock_gettime(Process::CLOCK_MONOTONIC) - started)
      response
    end
  end
  SkillBench::Clients::RequestBuilder.singleton_class.prepend(Recorder)

  class << self
    # Runs the eval in a temporary project, so no config or history file of yours is touched.
    #
    # @param out [IO] where the report goes
    # @return [Boolean] true when the run passed
    def run(out: $stdout)
      @replies = []
      Dir.mktmpdir('skill-bench-live-') do |dir|
        prepare(dir)
        Dir.chdir(dir) { eval_passed?(out) }
      end
    ensure
      @replies = nil
    end

    # Stops a request to any other address before it is sent. A `base_url` or a
    # `request_path` can move it. Does nothing outside {run}.
    #
    # @param connection [Faraday::Connection] the client's connection
    # @param path [String] the request path
    # @return [void]
    # @raise [ArgumentError] naming the settings, never their values
    def check_destination!(connection, path)
      return unless @replies
      return if connection.build_exclusive_url(path).to_s == ENDPOINT

      raise ArgumentError, "not sent: the address is not #{ENDPOINT}. Check base_url and request_path in ~/skill-bench.json and the OpenAI variables."
    end

    # Notes one reply. Does nothing outside {run}.
    #
    # @param body [Hash] the request body
    # @param response [Faraday::Response] the reply
    # @param seconds [Float] how long the request took
    # @return [void]
    def record(body, response, seconds)
      return unless @replies

      reply = response.body.is_a?(Hash) ? response.body : {}
      choice = reply.dig('choices', 0) || {}
      @replies << { judge: !body[:tools], status: response.status, seconds: seconds, model: reply['model'],
                    finish_reason: choice['finish_reason'], tool_calls: Array(choice.dig('message', 'tool_calls')).size }
    end

    private

    def prepare(dir)
      FileUtils.mkdir_p([File.join(dir, 'evals'), File.join(dir, 'skills')])
      FileUtils.cp_r(File.join(ROOT, 'evals/skills', EVAL, 'basic'), File.join(dir, 'evals', EVAL))
      FileUtils.cp_r(File.join(ROOT, 'skills', EVAL), File.join(dir, 'skills', EVAL))
      # Set both command keys, so a home skill-bench.json cannot let the model run commands on the host.
      config = { provider: 'openai', config: { model: MODEL, api_key: nil },
                 allowed_commands: %w[ls cat], allow_host_execution: false }
      File.write(File.join(dir, 'skill-bench.json'), JSON.pretty_generate(config))
    end

    # Stops before any paid request when another model or endpoint would be called.
    def eval_passed?(out)
      SkillBench::Config.reset
      provider = SkillBench::Services::ProviderResolver.call
      return passed?(out, [provider[:error].message]) unless provider[:success]

      model, base_url = provider[:config].values_at(:model, :base_url)
      return passed?(out, ["configured model is #{model}, not #{MODEL}; unset the variable that names it"]) unless model == MODEL
      return passed?(out, ['a base_url is configured; unset SKILL_BENCH_OPENAI_BASE_URL or OPENAI_BASE_URL']) if base_url

      result = SkillBench::Services::RunnerService.call(eval_name: EVAL, skill_names: [EVAL])
      describe(out, result)
      passed?(out, problems(result))
    end

    def describe(out, result)
      @replies.each do |reply|
        out.puts format('%<who>-5s %<status>s %<seconds>5.1fs finish_reason=%<finish_reason>s tool_calls=%<tool_calls>d model=%<model>s',
                        who: reply[:judge] ? 'judge' : 'agent', **reply.except(:judge))
      end
      out.puts "tokens=#{result.dig(:tokens, :total_tokens)} cost=#{result[:cost]} cut_off=#{result[:cut_off]}"
    end

    def problems(result)
      answered = @replies.select { |reply| reply[:status] == 200 }
      agents, judges = answered.partition { |reply| !reply[:judge] }
      found = []
      found << "the eval failed: #{result.dig(:response, :error, :message)}" unless result[:success]
      found << "a run hit the step limit: #{result[:cut_off].join(', ')}" unless Array(result[:cut_off]).empty?
      found << 'no agent reply had a tool call' if agents.none? { |reply| reply[:tool_calls].positive? }
      found << "expected 2 judge replies, got #{judges.size}" if judges.size < 2
      found + reply_problems(answered)
    end

    def reply_problems(answered)
      finished = answered.map { |reply| reply[:finish_reason] } & BAD_FINISH_REASONS
      others = answered.map { |reply| reply[:model].to_s }.reject { |model| model.start_with?(MODEL) }.uniq

      finished.map { |reason| "a reply ended with finish_reason #{reason}" } +
        others.map { |model| "a reply came from model #{model.inspect}" }
    end

    # Prints the problems, or the pass line when there are none.
    def passed?(out, found)
      found.each { |problem| out.puts "FAIL: #{problem}" }
      out.puts "PASS: #{MODEL} ran #{EVAL} with tool calls and both judge requests." if found.empty?
      found.empty?
    end
  end
end

if $PROGRAM_NAME == __FILE__
  if ENV['SKILL_BENCH_LIVE_TEST'] == '1'
    exit(LiveTest.run ? 0 : 1)
  else
    puts 'Skipped: the live test makes paid OpenAI calls. Set SKILL_BENCH_LIVE_TEST=1 to run it.'
  end
end
