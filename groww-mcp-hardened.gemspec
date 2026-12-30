# frozen_string_literal: true

require_relative "lib/groww_mcp/version"

Gem::Specification.new do |spec|
  spec.name = "groww-mcp-hardened"
  spec.version = GrowwMcp::VERSION
  spec.authors = ["Jai Rajput (upstream)", "Sunand Kumar (hardened fork)"]
  spec.summary = "READ-ONLY hardened fork of developerJai/groww-mcp (Phase 1)"
  spec.description = "Private read-only MCP server for Groww portfolio/market queries. " \
                     "Forked from developerJai/groww-mcp at commit " \
                     "#{GrowwMcp::UPSTREAM_COMMIT}. Order placement code is deleted; " \
                     "this build cannot place, modify, or cancel orders. " \
                     "Not published to RubyGems; run from source only. " \
                     "Never install the unrelated public 'groww-mcp' gem expecting this fork."
  spec.homepage = "https://github.com/developerjai/groww-mcp"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.1.0"

  spec.files = Dir["lib/**/*", "bin/*", "LICENSE", "README.md", "CHANGES.md", ".env.example"]
  spec.bindir = "bin"
  spec.executables = ["groww-mcp-hardened"]

  spec.add_dependency "mcp", "~> 0.21.0"
  spec.add_dependency "rotp", "~> 6.3.0"
end
