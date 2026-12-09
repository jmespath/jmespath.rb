# frozen_string_literal: true
Gem::Specification.new do |spec|
  spec.name          = 'jmespath'
  spec.version       = File.read(File.expand_path('../VERSION', __FILE__)).strip
  spec.summary       = 'JMESPath - Ruby Edition'
  spec.description   = 'Implements JMESPath for Ruby'
  spec.author        = 'Trevor Rowe'
  spec.email         = 'trevorrowe@gmail.com'
  spec.homepage      = 'https://github.com/jmespath/jmespath.rb'
  spec.license       = 'Apache-2.0'
  spec.metadata      = {
    "changelog_uri" => "https://github.com/jmespath/jmespath.rb/releases/tag/v#{spec.version}",
  }
  spec.require_paths = ['lib']
  spec.executables   = Dir['bin/**'].map(&File.method(:basename))
  spec.files         = Dir['lib/**/*.rb'] + %w[LICENSE.txt VERSION]
end
