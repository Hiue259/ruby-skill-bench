# frozen_string_literal: true

require 'pathname'
require_relative 'read_file'
require_relative 'write_file'
require_relative 'run_command'
require_relative 'argument_parser'

module SkillBench
  module Tools
    # Dispatches tool execution based on the tool name, coordinating parsing and invocation.
    class Dispatcher
      # Executes a specified tool with the given arguments within a working directory.
      #
      # @param name [String] The name of the tool to execute (e.g., 'read_file').
      # @param arguments [String] A JSON string containing the arguments for the tool.
      # @param working_dir [String] The base directory in which the tool should operate.
      # @param container_id [String, nil] The Docker container ID for isolated execution.
      # @return [String] The tool result, or an error message when the arguments are unusable.
      # @raise [StandardError] when execution fails or the tool is unknown
      def self.call(name, arguments, working_dir, container_id = nil)
        parsed = ArgumentParser.call(arguments, required: required_keys(name))
        return "Error: Invalid arguments. #{parsed.dig(:response, :error, :message)}" unless parsed[:success]

        working_dir_path = Pathname.new(working_dir).expand_path

        execute_tool(name, parsed.dig(:response, :args), working_dir_path, container_id)
      rescue StandardError => e
        log_error(e)
        raise
      end

      class << self
        private

        # The keys the tool's definition requires. None for an unknown tool.
        def required_keys(name)
          definition = Registry.definitions.find { |tool| tool.dig(:function, :name) == name }
          definition&.dig(:function, :parameters, :required) || []
        end

        def log_error(exception)
          msg = "#{exception.message}\n#{exception.backtrace.first(5).join("\n")}"
          if defined?(Rails) && Rails.respond_to?(:logger) && Rails.logger
            Rails.logger.error(msg)
          elsif !defined?(Minitest)
            warn("Dispatcher Error: #{msg}")
          end
        end

        def execute_tool(name, args, working_dir_path, container_id)
          path = args['path']
          case name
          when 'read_file'
            ReadFile.call(path, working_dir_path)
          when 'write_file'
            WriteFile.call(path, args['content'], working_dir_path)
          when 'run_command'
            RunCommand.call(args['command'], working_dir_path, container_id)
          else
            raise StandardError, "Unknown tool '#{name}'"
          end
        end
      end
    end
  end
end
