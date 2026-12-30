# frozen_string_literal: true

require_relative "test_helper"

class TestClient < Minitest::Test
  def test_url_escaping_of_order_id
    seen = nil
    transport = lambda do |uri, _req|
      seen = uri.to_s
      FakeResponse.new(200, JSON.generate({ ok: true }))
    end
    fake_client(transport: transport).order_detail("../../etc/passwd?x=1")
    assert_includes seen, "..%2F..%2Fetc%2Fpasswd%3Fx%3D1"
    refute_includes seen, "../"
  end

  def test_error_body_is_redacted
    transport = ->(_uri, _req) { FakeResponse.new(500, JSON.generate({ secret: "leak-me", ucc: "ABC123" })) }
    error = assert_raises(GrowwMcp::ApiError) { fake_client(transport: transport).holdings }
    refute_includes error.message, "leak-me"
    refute_includes error.message, "ABC123"
    assert_includes error.message, "500"
  end

  def test_429_backoff_then_success
    calls = 0
    sleeps = []
    transport = lambda do |_uri, _req|
      calls += 1
      calls < 3 ? FakeResponse.new(429, "{}", { "retry-after" => "2" }) : FakeResponse.new(200, '{"ok":true}')
    end
    result = fake_client(transport: transport, sleeper: ->(s) { sleeps << s }).holdings
    assert_equal true, result["ok"]
    assert_equal [2.0, 2.0], sleeps
  end

  def test_429_gives_up_bounded
    transport = ->(_uri, _req) { FakeResponse.new(429, "{}", {}) }
    assert_raises(GrowwMcp::RateLimitError) { fake_client(transport: transport).holdings }
  end

  def test_401_refreshes_once
    auths = []
    transport = lambda do |_uri, req|
      auths << req["Authorization"]
      auths.length == 1 ? FakeResponse.new(401, "{}") : FakeResponse.new(200, '{"ok":true}')
    end
    assert_equal true, fake_client(transport: transport).holdings["ok"]
    assert_equal ["Bearer test-token", "Bearer refreshed-token"], auths
  end

  def test_ltp_symbol_cap
    assert_raises(GrowwMcp::ApiError) { fake_client.ltp(Array.new(51, "RELIANCE")) }
    assert_raises(GrowwMcp::ApiError) { fake_client.ohlc([]) }
  end

  CSV_BODY = <<~CSV
    exchange,segment,trading_symbol,name,isin
    NSE,CASH,RELIANCE,Reliance Industries,INE002A01018
    NSE,CASH,TCS,Tata Consultancy,INE467B01029
    NSE,FNO,NIFTYFUT,Nifty Future,INE000000000
  CSV

  def test_search_limit_bounds_and_cash_only
    Dir.mktmpdir do |dir|
      client = fake_client(downloader: ->(_url) { [200, CSV_BODY, {}] },
                           cache_dir: File.join(dir, "cache"))
      assert_equal 1, client.search_instruments("reliance", limit: 0).length
      results = client.search_instruments("nifty", limit: 500)
      assert_empty results, "FNO rows must be filtered out"
      assert_equal "RELIANCE", client.instrument_detail("reliance")["trading_symbol"]
    end
  end

  def test_cache_dir_private_atomic_and_status_checked
    Dir.mktmpdir do |dir|
      cache = File.join(dir, "cache")
      client = fake_client(downloader: ->(_url) { [200, CSV_BODY, {}] }, cache_dir: cache)
      client.download_instruments
      assert_equal 0o700, File.stat(cache).mode & 0o777
      path = File.join(cache, "instruments.csv")
      assert_equal 0o600, File.stat(path).mode & 0o777
      assert_empty Dir.glob(File.join(cache, ".instruments.csv.tmp-*"))

      bad = fake_client(downloader: ->(_url) { [500, "error body leak", {}] },
                        cache_dir: File.join(dir, "cache2"))
      error = assert_raises(GrowwMcp::ApiError) { bad.download_instruments }
      refute_includes error.message, "leak"
      refute File.exist?(File.join(dir, "cache2", "instruments.csv"))

      poison = fake_client(downloader: ->(_url) { [200, "<html>not csv</html>", {}] },
                           cache_dir: File.join(dir, "cache3"))
      assert_raises(GrowwMcp::ApiError) { poison.download_instruments }
    end
  end

  def test_calculate_margin_is_only_post_and_cnc_forced
    seen = nil
    transport = lambda do |uri, req|
      seen = [uri.to_s, req.method, JSON.parse(req.body)]
      FakeResponse.new(200, '{"margin":1}')
    end
    ctx = { client: fake_client(transport: transport) }
    GrowwMcp::Tools::CalculateMargin.call(
      server_context: ctx,
      orders: [{ "trading_symbol" => "RELIANCE", "transaction_type" => "BUY",
                 "quantity" => 1, "order_type" => "MARKET", "product" => "MIS" }]
    )
    assert_equal "POST", seen[1]
    assert_includes seen[0], "/v1/margins/detail/orders"
    assert_equal "CNC", seen[2].first["product"]
  end
end
