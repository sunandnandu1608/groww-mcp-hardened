# frozen_string_literal: true

require "net/http"
require "json"
require "uri"
require "csv"
require "erb"
require "fileutils"
require_relative "redaction"
require_relative "rate_limiter"

module GrowwMcp
  class ApiError < StandardError; end
  class RateLimitError < ApiError; end
  class ForbiddenError < ApiError; end
  class StaleTokenRetry < StandardError; end
  class RateLimitRetry < StandardError; end

  # READ-ONLY Groww client (Phase 1 hardened fork).
  #
  # There is deliberately no code path here that can place, modify, or
  # cancel an order or smart order: those methods and endpoints were
  # deleted, not disabled. The only non-GET request is calculate_margin,
  # a pure margin calculation (POST /v1/margins/detail/orders) that
  # creates no order and changes no account state, plus token generation
  # in Auth. Everything else is GET.
  class Client
    BASE_URL = "https://api.groww.in"
    INSTRUMENTS_URL = "https://growwapi-assets.groww.in/instruments/instrument.csv"
    MAX_RETRIES = 3
    RETRY_DELAY = 0.5
    MAX_429_RETRIES = 3
    MAX_BACKOFF = 30
    INSTRUMENTS_CACHE_TTL = 24 * 60 * 60
    MAX_SYMBOLS = 50
    MAX_SEARCH_LIMIT = 100

    # transport.call(uri, request) -> response responding to #code, #body,
    # and optionally #[](header). Injectable for tests (no network).
    # downloader.call(url) -> [status_int, body_string, headers_hash]
    def initialize(auth, env: ENV, transport: nil, downloader: nil,
                   rate_limiter: nil, sleeper: ->(s) { sleep(s) },
                   clock: -> { Time.now }, cache_dir: nil)
      @auth = auth
      @env = env
      @transport = transport
      @downloader = downloader
      @rate_limiter = rate_limiter || RateLimiter.new
      @sleeper = sleeper
      @clock = clock
      @cache_dir = cache_dir
    end

    # === Portfolio (reads) ===

    def holdings
      get("/v1/holdings/user")
    end

    def positions(segment: nil)
      params = {}
      params[:segment] = segment if segment
      get("/v1/positions/user", params)
    end

    def margins
      get("/v1/margins/detail/user")
    end

    # Pure calculation; creates no order. Segment/product are restricted
    # by the tool layer to CASH/CNC.
    def calculate_margin(orders, segment:)
      post_calculation("/v1/margins/detail/orders", orders, params: { segment: segment })
    end

    # === Orders (reads only) ===

    def order_list(segment: nil, page: nil, page_size: nil)
      params = {}
      params[:segment] = segment if segment
      params[:page] = page if page
      params[:page_size] = page_size if page_size
      get("/v1/order/list", params)
    end

    def order_detail(order_id, segment: "CASH")
      get("/v1/order/detail/#{escape_segment(order_id)}", segment: segment)
    end

    def order_trades(order_id, segment: "CASH")
      get("/v1/order/trades/#{escape_segment(order_id)}", segment: segment)
    end

    # === Smart orders (list only) ===

    def smart_order_list(smart_order_type: nil, page: nil, page_size: nil)
      params = {}
      params[:smart_order_type] = smart_order_type if smart_order_type
      params[:page] = page if page
      params[:page_size] = page_size if page_size
      get("/v1/order-advance/list", params)
    end

    # === Live data (reads; Groww Live Data subscription may be required) ===

    def quote(trading_symbol, exchange: "NSE", segment: "CASH")
      get("/v1/live-data/quote",
          trading_symbol: trading_symbol, exchange: exchange, segment: segment)
    end

    def ltp(symbols, exchange: "NSE", segment: "CASH")
      check_symbol_count!(symbols)
      get("/v1/live-data/ltp", segment: segment,
                               exchange_symbols: exchange_symbols(symbols, exchange))
    end

    def ohlc(symbols, exchange: "NSE", segment: "CASH")
      check_symbol_count!(symbols)
      get("/v1/live-data/ohlc", segment: segment,
                                exchange_symbols: exchange_symbols(symbols, exchange))
    end

    def historical_candles(trading_symbol, start_time, end_time, exchange: "NSE",
                           segment: "CASH", interval_in_minutes: nil)
      params = {
        trading_symbol: trading_symbol, exchange: exchange, segment: segment,
        start_time: normalize_time(start_time), end_time: normalize_time(end_time),
      }
      params[:interval_in_minutes] = interval_in_minutes if interval_in_minutes
      get("/v1/historical/candle/range", params)
    end

    # === Instruments (local, public CSV) ===

    def search_instruments(query, limit: 20)
      limit = [[limit.to_i, 1].max, MAX_SEARCH_LIMIT].min
      q = query.to_s.downcase
      return [] if q.empty?

      matches = []
      instruments.each do |row|
        next unless row["segment"].to_s.casecmp?("CASH")

        symbol = row["trading_symbol"].to_s.downcase
        name = row["name"].to_s.downcase
        matches << row if symbol.include?(q) || name.include?(q)
      end
      matches.sort_by! do |row|
        symbol = row["trading_symbol"].to_s.downcase
        [symbol == q ? 0 : 1, symbol.start_with?(q) ? 0 : 1, symbol]
      end
      matches.first(limit).map(&:to_h)
    end

    def instrument_detail(trading_symbol, exchange: "NSE", segment: "CASH")
      instruments.each do |row|
        next unless row["trading_symbol"].to_s.casecmp?(trading_symbol.to_s)
        next if exchange && !row["exchange"].to_s.empty? &&
                !row["exchange"].casecmp?(exchange.to_s)
        next if segment && !row["segment"].to_s.empty? &&
                !row["segment"].casecmp?(segment.to_s)

        return row.to_h
      end
      nil
    end

    # Returns validated instruments CSV, using the private cache when fresh.
    def download_instruments
      instruments_csv
    end

    def cache_dir
      @cache_dir ||= begin
        dir = @env["GROWW_MCP_CACHE_DIR"]
        dir = nil if dir.nil? || dir.empty?
        dir ||= if @env["XDG_CACHE_HOME"] && !@env["XDG_CACHE_HOME"].empty?
                  File.join(@env["XDG_CACHE_HOME"], "groww-mcp-hardened")
                else
                  File.join(Dir.home, ".cache", "groww-mcp-hardened")
                end
        dir
      end
    end

    def instruments_cache_path
      File.join(cache_dir, "instruments.csv")
    end

    private

    def escape_segment(value)
      ERB::Util.url_encode(value.to_s)
    end

    def check_symbol_count!(symbols)
      count = Array(symbols).length
      raise ApiError, "Maximum #{MAX_SYMBOLS} symbols allowed per request." if count > MAX_SYMBOLS
      raise ApiError, "At least one symbol is required." if count.zero?
    end

    def exchange_symbols(symbols, exchange)
      Array(symbols).map { |s| s.to_s.include?("_") ? s.to_s : "#{exchange}_#{s}" }.join(",")
    end

    def normalize_time(value)
      return value if value.is_a?(String)

      n = value.to_i
      n < 1_000_000_000_000 ? n * 1000 : n
    end

    def instruments
      if @instruments.nil? || (@clock.call - @instruments_loaded_at) > INSTRUMENTS_CACHE_TTL
        @instruments = CSV.parse(instruments_csv, headers: true)
        @instruments_loaded_at = @clock.call
      end
      @instruments
    end

    def instruments_csv
      path = instruments_cache_path
      if File.file?(path) && (@clock.call - File.mtime(path)) < INSTRUMENTS_CACHE_TTL
        data = File.read(path)
        return data if valid_instruments_csv?(data)
      end

      data = fetch_instruments_csv
      write_cache_atomically(path, data)
      data
    end

    def valid_instruments_csv?(data)
      return false if data.nil? || data.bytesize < 50

      header = data.lines.first.to_s.downcase
      header.include?("trading_symbol") && header.include?("exchange") &&
        data.lines.count >= 2
    end

    def fetch_instruments_csv
      status, body, = @downloader ? @downloader.call(INSTRUMENTS_URL) : download_with_redirects(INSTRUMENTS_URL)
      unless (200..299).cover?(status.to_i)
        raise ApiError, "Instruments download failed (#{status.to_i}). " \
                        "Response body withheld by redaction policy."
      end
      unless valid_instruments_csv?(body)
        raise ApiError, "Instruments download failed content sanity check; refusing to cache."
      end

      body
    end

    def download_with_redirects(url, redirects_left = 3)
      uri = URI(url)
      unless uri.scheme == "https" && %w[growwapi-assets.groww.in api.groww.in].include?(uri.host)
        raise ApiError, "Refusing instruments download from non-Groww host."
      end

      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = true
      http.open_timeout = 10
      http.read_timeout = 30
      response = http.request(Net::HTTP::Get.new(uri))

      if response.is_a?(Net::HTTPRedirection) && response["location"] && redirects_left.positive?
        return download_with_redirects(URI.join(url, response["location"]).to_s,
                                       redirects_left - 1)
      end

      [response.code.to_i, response.body.to_s, {}]
    end

    def write_cache_atomically(path, data)
      dir = File.dirname(path)
      FileUtils.mkdir_p(dir)
      File.chmod(0o700, dir)
      tmp = File.join(dir, ".instruments.csv.tmp-#{Process.pid}")
      File.open(tmp, "w", 0o600) { |f| f.write(data) }
      File.rename(tmp, path)
      File.chmod(0o600, path)
    end

    def get(path, params = {})
      uri = URI("#{BASE_URL}#{path}")
      uri.query = URI.encode_www_form(params) unless params.empty?
      request = Net::HTTP::Get.new(uri)
      execute(uri, request)
    end

    # Only used for calculate_margin (pure calculation, no state change).
    def post_calculation(path, body, params: {})
      uri = URI("#{BASE_URL}#{path}")
      uri.query = URI.encode_www_form(params) unless params.empty?
      request = Net::HTTP::Post.new(uri)
      request["Content-Type"] = "application/json"
      request.body = body.to_json
      execute(uri, request)
    end

    def execute(uri, request)
      retries = 0
      rate_retries = 0
      auth_retried = false
      request["Authorization"] = "Bearer #{@auth.ensure_token!}"
      request["Accept"] = "application/json"
      request["X-API-VERSION"] = "1.0"

      begin
        @rate_limiter.throttle!
        response = perform(uri, request)
        status = response.code.to_i

        case status
        when 200..299
          begin
            JSON.parse(response.body.to_s)
          rescue JSON::ParserError
            raise ApiError, "Groww API returned a non-JSON response."
          end
        when 401
          if auth_retried
            raise ApiError, "Groww API error (401): token expired or invalid. " \
                            "Groww tokens expire daily at 6 AM IST; check credentials/approval."
          end
          raise StaleTokenRetry
        when 403
          raise ForbiddenError, "Access forbidden (403). This endpoint may require " \
                                "the Groww Live Data subscription."
        when 429
          rate_retries += 1
          if rate_retries <= MAX_429_RETRIES
            @sleeper.call(backoff_delay(response, rate_retries))
            raise RateLimitRetry
          end
          raise RateLimitError, "Rate limited by Groww (429) after #{MAX_429_RETRIES} retries. Try again later."
        else
          raise ApiError, Redaction.api_error_message(status)
        end
      rescue RateLimitRetry
        retry
      rescue StaleTokenRetry
        auth_retried = true
        @auth.invalidate!
        request["Authorization"] = "Bearer #{@auth.ensure_token!}"
        retry
      rescue Net::OpenTimeout, Net::ReadTimeout, Errno::ECONNRESET => e
        # All requests here are reads (or a pure margin calculation), so
        # bounded retry cannot duplicate an order.
        retries += 1
        if retries <= MAX_RETRIES
          @sleeper.call(RETRY_DELAY * retries)
          retry
        end
        raise ApiError, "Network error after #{MAX_RETRIES} retries (#{e.class})."
      end
    end

    def backoff_delay(response, attempt)
      retry_after = response["retry-after"] rescue nil
      delay = retry_after ? retry_after.to_f : RETRY_DELAY * (2**(attempt - 1))
      [[delay, 0.1].max, MAX_BACKOFF].min
    end

    def perform(uri, request)
      return @transport.call(uri, request) if @transport

      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = true
      http.open_timeout = 10
      http.read_timeout = 15
      http.request(request)
    end
  end
end
