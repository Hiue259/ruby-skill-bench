# frozen_string_literal: true

require 'rubygems/package'
require 'pathname'
require 'tmpdir'
require 'uri'
require_relative 'error_logger'

module SkillBench
  # Verifies that a built gem package includes the files required for release.
  class PackageVerifier
    # Raised when a built gem package is missing required files.
    class Error < StandardError; end

    # Files that must be present for a usable evaluator gem package.
    REQUIRED_FILES = %w[
      README.md
      LICENSE
      bin/skill-bench
      docs/architecture.md
      docs/testing-guide.md
      lib/skill_bench.rb
      lib/skill_bench/config/applier.rb
      lib/skill_bench/config/defaults.rb
      lib/skill_bench/config/env_overrides.rb
      lib/skill_bench/config/facade_readers.rb
      lib/skill_bench/config/facade_writers.rb
      lib/skill_bench/config/json_loader.rb
      lib/skill_bench/config/store.rb
      lib/skill_bench/package_verifier.rb
      lib/skill_bench/execution/source_path_resolver.rb
      lib/skill_bench/execution/docker/Dockerfile
      lib/skill_bench/execution/docker/.dockerignore
      lib/skill_bench/runner.rb
    ].freeze

    INLINE_LINK = /\]\(\s*(?:<([^>\n]+)>|([^\s)]+))/
    REFERENCE_LINK = /^ {0,3}\[[^\]\n]+\]:\s*(?:<([^>\n]+)>|([^\s]+))/
    private_constant :INLINE_LINK, :REFERENCE_LINK

    # Verifies that a gem package includes required release files.
    #
    # @param package_path [String] path to the built `.gem` file
    # @param required_files [Array<String>] files that must be present in the gemspec payload
    # @return [Hash] result envelope with package verification details
    def self.call(package_path:, required_files: REQUIRED_FILES)
      new(package_path:, required_files:).call
    end

    # Initializes the verifier.
    #
    # @param package_path [String] path to the built `.gem` file
    # @param required_files [Array<String>] files that must be present in the gemspec payload
    # @return [PackageVerifier] a verifier instance
    def initialize(package_path:, required_files: REQUIRED_FILES)
      @package_path = package_path
      @required_files = required_files
    end

    # Verifies that the configured package contains all required files.
    #
    # @return [Hash] result envelope with package verification details
    def call
      package = Gem::Package.new(@package_path)
      files = package.spec.files
      missing = @required_files - files
      return failure("Missing packaged files: #{missing.join(', ')}") if missing.any?

      broken = broken_links(package, files)
      return failure("Missing packaged link targets: #{broken.join(', ')}") if broken.any?

      { success: true, response: { missing_files: [], packaged_files: files } }
    rescue StandardError => e
      SkillBench::ErrorLogger.log_error(e, 'PackageVerifier Error')
      failure(e.message)
    end

    private

    def broken_links(package, files)
      Dir.mktmpdir do |dir|
        package.extract_files(dir, '*.md')
        files.grep(/\.md\z/).flat_map do |file|
          targets = markdown_targets(File.read(File.join(dir, file), encoding: 'UTF-8'))
          targets.reject { |target| packaged_target?(files, file, target) }.map { |target| "#{file}: #{target}" }
        end
      end
    end

    def markdown_targets(markdown)
      prose = markdown_prose(markdown)
      prose.scan(INLINE_LINK).concat(prose.scan(REFERENCE_LINK)).map { |angled, plain| angled || plain }.uniq
    end

    def markdown_prose(markdown)
      fence = nil
      markdown.lines.filter_map do |line|
        marker = line[/\A {0,3}(`{3,}|~{3,})/, 1]
        if fence
          fence = nil if marker&.start_with?(fence)
          next
        end
        if marker
          fence = marker
          next
        end

        line.gsub(/(`+).*?\1/, '')
      end.join
    end

    def packaged_target?(files, source, target)
      return true if target.match?(%r{\A(?:[a-z][a-z\d+.-]*:|[/#?])}i)

      path = URI::DEFAULT_PARSER.unescape(target.split(/[?#]/, 2).first)
      resolved = Pathname.new(File.join(File.dirname(source), path)).cleanpath.to_s
      files.include?(resolved) || files.any? { |file| file.start_with?("#{resolved}/") }
    end

    def failure(message)
      {
        success: false,
        response: {
          error: { message: message }
        }
      }
    end
  end
end
