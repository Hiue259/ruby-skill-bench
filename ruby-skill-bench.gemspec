# frozen_string_literal: true

require_relative 'lib/skill_bench/version'

Gem::Specification.new do |spec|
  spec.name          = 'ruby-skill-bench'
  spec.version       = SkillBench::VERSION
  spec.authors       = ['Ismael Marin']
  spec.email         = ['ismael.marin@gmail.com']
  spec.summary       = 'The evaluation engine for AI Agent Skills benchmarking.'
  spec.homepage      = 'https://github.com/igmarin/ruby-skill-bench'
  spec.description   = <<~DESC
    ruby-skill-bench orchestrates evaluation runs of AI coding agents
    inside isolated git sandboxes, then scores the results using an
    LLM-powered judge.
  DESC
  spec.license = 'MIT'
  spec.required_ruby_version = '>= 3.3'

  # Include non-Ruby Docker build context so gem installs can activate container isolation.
  # Dir globs skip dotfiles — list .dockerignore explicitly.
  spec.files = Dir.chdir(__dir__) do
    Dir[
      'lib/**/*.rb',
      'lib/skill_bench/execution/docker/**/*',
      'lib/skill_bench/execution/docker/.dockerignore',
      'bin/*',
      'docs/**/*.md',
      'README.md',
      'LICENSE'
    ]
  end
  spec.bindir        = 'bin'
  spec.executables   = ['skill-bench']
  spec.require_paths = ['lib']

  # Runtime dependencies
  spec.add_dependency 'cgi',      '~> 0.5.2'
  spec.add_dependency 'faraday',  '~> 2.14'
  spec.add_dependency 'json',     '>= 2.21.2', '< 4'
  spec.add_dependency 'parallel', '~> 2.0'
  spec.metadata['rubygems_mfa_required'] = 'true'
  spec.metadata['source_code_uri'] = spec.homepage
  spec.metadata['changelog_uri'] = "#{spec.homepage}/blob/main/CHANGELOG.md"
  spec.metadata['documentation_uri'] = "#{spec.homepage}/blob/main/README.md"
  spec.metadata['bug_tracker_uri'] = "#{spec.homepage}/issues"
end
