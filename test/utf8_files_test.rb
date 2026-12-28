# frozen_string_literal: true

require 'test_helper'
require 'fileutils'
require 'open3'
require 'tmpdir'

# Project files are UTF-8, whatever the locale of the process.
class Utf8FilesTest < Minitest::Test
  LIB = File.expand_path('../lib', __dir__)
  EXE = File.expand_path('../bin/skill-bench', __dir__)
  C_LOCALE = { 'LANG' => 'C', 'LC_ALL' => 'C' }.freeze

  FILES = {
    'skill-bench.json' => '{"provider": "mock", "note": "caf茅 鈥?"}',
    'skills/demo/SKILL.md' => "# Demo 鈥? caf茅\n",
    'evals/demo/task.md' => "Say hello 鈥? caf茅.\n",
    'evals/demo/criteria.json' => JSON.generate(
      context: 'caf茅 鈥?', pass_threshold: 0, minimum_delta: 0,
      dimensions: { correctness: 30, skill_adherence: 25, code_quality: 20, test_coverage: 15, documentation: 10 }
                    .map { |name, max_score| { name: name, max_score: max_score } }
    ),
    'evals/demo/metadata.json' => '{"context_mode": "skill_bundle_xml", "note": "鈥?"}',
    'evals/demo/follow_ups.json' => '["And again 鈥?"]',
    'evals/demo/source/notes.md' => "na茂ve 鈥?\n"
  }.freeze

  def test_a_run_with_non_ascii_files_is_scored_without_a_utf8_locale
    in_project do |dir|
      output, status = run_eval(dir)

      assert_includes output, '"success": true', output
      refute_includes output, 'invalid byte sequence'
      assert_predicate status, :success?, output
    end
  end

  def test_source_files_are_inlined_without_a_utf8_locale
    in_project do |dir|
      script = <<~RUBY
        require 'skill_bench'
        prompt = SkillBench::Services::PromptBuilderService.build_baseline(SkillBench::Models::Eval.load('evals/demo'))
        $stdout.binmode.write(prompt)
      RUBY

      output, errors, status = ruby_in_c_locale(dir, script)

      assert_predicate status, :success?, errors
      assert_includes output.force_encoding(Encoding::UTF_8), 'na茂ve 鈥?'
      refute_includes errors, 'left out'
    end
  end

  def test_the_pack_registry_loads_without_a_utf8_locale
    in_project do |dir|
      File.write(File.join(dir, 'registry.json'), '{"packs": {"caf茅": {}}}')
      script = "require 'skill_bench'; puts SkillBench::Registry::PackResolver.new('registry.json').pack_names.size"

      output, errors, status = ruby_in_c_locale(dir, script)

      assert_predicate status, :success?, errors
      assert_equal "1\n", output
    end
  end

  def test_the_trend_history_loads_without_a_utf8_locale
    in_project do |dir|
      File.write(File.join(dir, 'trends.json'), '[{"eval_name": "caf茅"}]', encoding: Encoding::UTF_8)
      script = "require 'skill_bench'; puts SkillBench::TrendTracker::Persistence.new('trends.json').load.size"

      output, errors, status = ruby_in_c_locale(dir, script)

      assert_predicate status, :success?, errors
      assert_equal "1\n", output
    end
  end

  def test_a_file_that_is_not_utf8_is_named
    (FILES.keys - ['skill-bench.json']).each do |name|
      in_project do |dir|
        File.binwrite(File.join(dir, name), "\"caf\xE9\"".b)

        output, status = run_eval(dir)

        refute_predicate status, :success?, "#{name}: #{output}"
        assert_match(/#{Regexp.escape(name)} is not valid UTF-8/, output.scrub, name)
      end
    end
  end

  def test_an_invalid_config_file_gets_the_json_result_of_a_config_error
    in_project do |dir|
      File.binwrite(File.join(dir, 'skill-bench.json'), "\"caf\xE9\"".b)

      output, status = run_eval(dir)

      refute_predicate status, :success?, output
      assert_includes output.scrub, '"success": false'
      assert_match(/skill-bench\.json is not valid UTF-8\.(?!\.)/, output.scrub)
    end
  end

  def test_validate_still_prints_its_report
    { 'skill-bench.json' => '[FAIL] config', 'evals/demo/criteria.json' => '[FAIL] criteria' }.each do |name, line|
      in_project do |dir|
        File.binwrite(File.join(dir, name), "\"caf\xE9\"".b)

        output, status = skill_bench(dir, 'validate', '--criteria', 'evals/demo/criteria.json')

        refute_predicate status, :success?, output
        assert_includes output.scrub, line, name
        assert_includes output.scrub, 'provider key', name
      end
    end
  end

  def test_no_agent_starts_when_the_skill_section_cannot_be_read
    in_project do |dir|
      SkillBench::Services::PromptBuilderService.stubs(:build_context).raises(SkillBench::ProjectFile::InvalidEncodingError, 'x')
      SkillBench::Services::AgentSpawnerService.expects(:call).never

      Dir.chdir(dir) do
        assert_raises(SkillBench::ProjectFile::InvalidEncodingError) do
          SkillBench::Services::RunnerService.call(eval_name: 'demo', skill_names: ['demo'])
        end
      end
    end
  end

  private

  def in_project
    Dir.mktmpdir('utf8_files') do |dir|
      FILES.each do |name, content|
        FileUtils.mkdir_p(File.dirname(File.join(dir, name)))
        File.write(File.join(dir, name), content, encoding: Encoding::UTF_8)
      end
      yield dir
    end
  end

  def run_eval(dir)
    skill_bench(dir, 'run', 'demo', '--skill', 'demo', '--format', 'json')
  end

  def skill_bench(dir, *arguments)
    output, status = Open3.capture2e(C_LOCALE, RbConfig.ruby, '-I', LIB, EXE, *arguments, chdir: dir, binmode: true)
    [output.force_encoding(Encoding::UTF_8), status]
  end

  def ruby_in_c_locale(dir, script)
    Open3.capture3(C_LOCALE, RbConfig.ruby, '-I', LIB, '-e', script.b, chdir: dir, binmode: true)
  end
end
