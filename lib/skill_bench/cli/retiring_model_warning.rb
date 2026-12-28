# frozen_string_literal: true

require_relative '../config'
require_relative '../models/config'

module SkillBench
  module Cli
    # Warns on stderr when the configured OpenAI model is about to be shut down.
    module RetiringModelWarning
      # OpenAI's shutdown of 2027-01-14: four models, each also as a dated snapshot.
      # @see https://developers.openai.com/api/docs/deprecations
      MODELS = /\Agpt-4(?:o|\.1)(?:-mini)?(?:-\d{4}-\d{2}-\d{2})?\z/
      private_constant :MODELS

      # Prints the warning, if there is a reason to. It never stops the command,
      # because a gateway may still serve the old name.
      #
      # @param config_path [String] the project's config file
      # @return [void]
      def self.call(config_path = SkillBench::Config::CONFIG_FILENAME)
        provider = Models::Config.loaded(config_path).to_provider
        return unless provider&.name == 'openai'

        model = provider.model.to_s
        return unless MODELS.match?(model)

        warn "Warning: OpenAI shuts down #{model} on January 14, 2027. Change the model to gpt-6-luna, " \
             'in config.model, SKILL_BENCH_OPENAI_MODEL or OPENAI_MODEL. The variables win over the file.'
      rescue SystemCallError, JSON::ParserError, ArgumentError
        # The command itself reports a config that it cannot use.
      end
    end
  end
end
