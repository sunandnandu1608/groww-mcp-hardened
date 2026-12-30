# frozen_string_literal: true

require_relative "test_helper"

class TestAuthRedactionEnv < Minitest::Test
  def test_auth_precedence_api_key_over_totp_over_manual
    env = { "GROWW_ACCESS_TOKEN" => "manual", "GROWW_TOTP_KEY" => "k",
            "GROWW_TOTP_SECRET" => "s", "GROWW_API_KEY" => "ak",
            "GROWW_API_SECRET" => "as" }
    assert_equal :api_key, GrowwMcp::Auth.new(env: env).configured_method
    env.delete("GROWW_API_KEY")
    assert_equal :totp, GrowwMcp::Auth.new(env: env).configured_method
    env.delete("GROWW_TOTP_KEY")
    assert_equal :manual, GrowwMcp::Auth.new(env: env).configured_method
  end

  def test_auth_missing_expiry_uses_fallback_not_forever
    now = Time.now
    poster = ->(_uri, _h, _b) { [200, JSON.generate({ token: "tok" })] }
    auth = GrowwMcp::Auth.new(env: { "GROWW_TOTP_KEY" => "k", "GROWW_TOTP_SECRET" => "s" },
                              http_poster: poster, clock: -> { now })
    auth.authenticate!
    assert_equal now + 3600, auth.token_expiry
    assert auth.token_valid?
  end

  def test_auth_error_redacts_body
    poster = ->(_uri, _h, _b) { [403, JSON.generate({ error: "secret-detail" })] }
    auth = GrowwMcp::Auth.new(env: { "GROWW_API_KEY" => "ak", "GROWW_API_SECRET" => "as" },
                              http_poster: poster)
    error = assert_raises(GrowwMcp::AuthError) { auth.authenticate! }
    refute_includes error.message, "secret-detail"
  end

  def test_identifier_redaction_recursive
    data = { "ucc" => "ABC", "holdings" => [{ "trading_symbol" => "TCS",
                                               "isin" => "INE467B01029",
                                               "dp_id" => "123", "quantity" => 5 }],
             "account_number" => "999", "email" => "a@b.c", "clear_cash" => 100 }
    out = GrowwMcp::Redaction.redact(data)
    assert_equal "[redacted]", out["ucc"]
    assert_equal "[redacted]", out["account_number"]
    assert_equal "[redacted]", out["email"]
    assert_equal "[redacted]", out["holdings"].first["dp_id"]
    assert_equal "TCS", out["holdings"].first["trading_symbol"]
    assert_equal "INE467B01029", out["holdings"].first["isin"]
    assert_equal 100, out["clear_cash"]
  end

  def test_env_loader_never_overwrites_and_strips_quotes
    env = { "EXISTING" => "real" }
    GrowwMcp::EnvLoader.parse_into(<<~ENVFILE, env)
      EXISTING=from-file
      QUOTED="hello world"
      SINGLE='x'
      export EXPORTED=yes
      # comment
    ENVFILE
    assert_equal "real", env["EXISTING"]
    assert_equal "hello world", env["QUOTED"]
    assert_equal "x", env["SINGLE"]
    assert_equal "yes", env["EXPORTED"]
  end

  def test_rate_limiter_waits_min_interval
    now = Time.at(0)
    sleeps = []
    limiter = GrowwMcp::RateLimiter.new(
      min_interval: 0.25,
      clock: -> { now },
      sleeper: ->(s) { sleeps << s; now += s }
    )
    limiter.throttle!
    now += 0.1
    limiter.throttle!
    assert_equal 1, sleeps.length
    assert_in_delta 0.15, sleeps.first, 0.001
  end
end
