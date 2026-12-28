# frozen_string_literal: true

require 'json'
require_relative '../project_file'

module SkillBench
  class Config
    # Reads skill-bench.json without ever repeating its contents.
    module JsonFile
      # A config file that is not valid JSON. The message names the file and the
      # place, never the parser's text, which can quote an API key.
      class ParseError < JSON::ParserError; end

      # @param path [String, Pathname] the config file
      # @return [Object] the parsed JSON, with symbol keys
      # @raise [ParseError] if the file is not valid JSON
      # @raise [SystemCallError] if the file cannot be read
      def self.read(path)
        JSON.parse(ProjectFile.read(path), symbolize_names: true)
      rescue ProjectFile::InvalidEncodingError => e
        # The callers of this method handle ParseError, and end its message themselves.
        raise ParseError, e.message.delete_suffix('.'), cause: nil
      rescue JSON::ParserError => e
        raise ParseError, "#{path} is not valid JSON#{place(e)}", cause: nil
      end

      # @param error [JSON::ParserError] the parser's error
      # @return [String] " (line 3, column 7)", or nothing when the parser gives no position
      def self.place(error)
        return '' unless error.respond_to?(:line) && error.line

        " (line #{error.line}, column #{error.column})"
      end
      private_class_method :place
    end
  end
end
