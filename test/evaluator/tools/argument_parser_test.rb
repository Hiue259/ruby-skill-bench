# frozen_string_literal: true

require 'test_helper'

module SkillBench
  module Tools
    # Tests for the SkillBench::Tools::Tools::ArgumentParser
    class ArgumentParserTest < Minitest::Test
      def test_valid_json
        result = ArgumentParser.call('{"key": "value"}')

        assert_equal({ success: true, response: { args: { 'key' => 'value' } } }, result)
      end

      def test_invalid_json
        result = ArgumentParser.call('invalid json')

        refute result[:success]
        assert_match(/not valid JSON: .*invalid/, result.dig(:response, :error, :message))
      end

      def test_a_missing_required_key_is_named
        result = ArgumentParser.call('{"path": "a.rb"}', required: %w[path content])

        assert_equal 'Missing: content.', result.dig(:response, :error, :message)
      end
    end
  end
end
