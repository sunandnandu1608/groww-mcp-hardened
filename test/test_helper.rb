# frozen_string_literal: true

# Stubs first: tests must never load real mcp/rotp gems or touch network.
$LOAD_PATH.unshift(File.expand_path("stubs", __dir__))
$LOAD_PATH.unshift(File.expand_path("../lib", __dir__))

require "minitest/autorun"
require "json"
require "tmpdir"
require "fileutils"
require "groww_mcp"

FakeResponse = Struct.new(:code, :body, :headers) do
  def [](key)
    (headers || {})[key.to_s.downcase]
  end
end

class FakeAuth
  def initialize(token = "test-token")
    @token = token
  end

  def ensure_token!
    @token
  end

  def invalidate!
    @token = "refreshed-token"
  end
end

def fake_client(transport: nil, downloader: nil, cache_dir: nil, sleeper: ->(_s) {}, rate_limiter: nil)
  GrowwMcp::Client.new(
    FakeAuth.new,
    env: {},
    transport: transport,
    downloader: downloader,
    cache_dir: cache_dir,
    sleeper: sleeper,
    rate_limiter: rate_limiter || GrowwMcp::RateLimiter.new(min_interval: 0)
  )
end
