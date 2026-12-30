# frozen_string_literal: true

module GrowwMcp
  class ModeError < StandardError; end

  # Phase 1 is READONLY by construction: write tools and order-mutating
  # client code do not exist in this codebase. The mode guard is a second,
  # fail-closed line of defence so a PAPER/LIVE/typo value can never start
  # a server that an operator believes is doing something it is not.
  def self.ensure_readonly_mode!(env = ENV)
    mode = env["GROWW_MCP_MODE"].to_s.strip
    return "READONLY" if mode.empty? || mode.casecmp?("READONLY")

    raise ModeError,
          "GROWW_MCP_MODE=#{mode.inspect} is not supported. This hardened fork is " \
          "Phase 1 READ-ONLY only: set GROWW_MCP_MODE=READONLY (or unset it). " \
          "PAPER/LIVE write modes are not included in this build."
  end
end
