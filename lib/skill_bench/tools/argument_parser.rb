# frozen_string_literal: true

require 'json'

module SkillBench
  module Tools
    # Parses and checks the JSON arguments of a tool call.
    class ArgumentParser
      # Parses a JSON object of arguments.
      #
      # @param arguments [String] The JSON string to parse.
      # @param required [Array<String>] Keys that must hold a string.
      # @return [Hash] `{ success: true, response: { args: Hash } }`, or
      #   `{ success: false, response: { error: { message: String } } }`.
      def self.call(arguments, required: [])
        args = JSON.parse(arguments)
        return failure('Expected a JSON object.') unless args.is_a?(Hash)

        problem = problem_with(args, required)
        problem ? failure(problem) : { success: true, response: { args: args } }
      rescue JSON::ParserError, TypeError => e
        failure("The arguments are not valid JSON: #{e.message}")
      end

      # The first thing wrong with the required keys.
      #
      # @param args [Hash] The parsed arguments.
      # @param required [Array<String>] Keys that must hold a string.
      # @return [String, nil] The reason, or nil when they are usable.
      def self.problem_with(args, required)
        missing = required - args.keys
        return "Missing: #{missing.join(', ')}." unless missing.empty?

        wrong = required.reject { |key| args[key].is_a?(String) }
        "'#{wrong.first}' must be a string." unless wrong.empty?
      end
      private_class_method :problem_with

      # A failed result.
      #
      # @param message [String] The reason.
      # @return [Hash] The service result.
      def self.failure(message)
        { success: false, response: { error: { message: message } } }
      end
      private_class_method :failure
    end
  end
end
