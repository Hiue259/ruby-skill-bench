# frozen_string_literal: true

module SkillBench
  class Config
    # Type rules for the settings that decide which commands an agent may run.
    module CommandSettings
      # Setting name => [what it must be, check].
      RULES = {
        allow_host_execution: ['must be true or false', ->(value) { [true, false].include?(value) }],
        allowed_commands: ['must be an array', ->(value) { value.is_a?(Array) }],
        command_argument_constraints: [
          'must be an object of arrays of texts',
          # A nested list or object would be matched as its printed form, which no argument contains.
          lambda do |value|
            value.is_a?(Hash) && value.values.all? do |list|
              list.nil? || (list.is_a?(Array) && list.none? { |item| item.is_a?(Array) || item.is_a?(Hash) })
            end
          end
        ],
        max_execution_time: ['must be a positive number', ->(value) { value.is_a?(Numeric) && value.positive? }]
      }.freeze

      # Checks the types of the command settings. A missing or null setting is unset.
      #
      # @param data [Hash] setting values by name
      # @return [Array<String>] one message per wrong type, naming the setting and never its value
      def self.errors(data)
        RULES.filter_map do |name, (rule, valid)|
          value = data[name]
          "'#{name}' #{rule}" unless value.nil? || valid.call(value)
        end
      end
    end
  end
end
