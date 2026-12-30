# frozen_string_literal: true

require "net/http"
require "json"
require "digest"
require "time"
require "rotp"
require_relative "redaction"

module GrowwMcp
  class AuthError < StandardError; end

  # Token acquisition only. Secrets are read from the environment, never
  # logged, never returned to MCP clients.
  # Precedence (safest first; a stale manual token never shadows a
  # refreshable method):
  #   1. GROWW_API_KEY + GROWW_API_SECRET   (daily approval on Groww site)
  #   2. GROWW_TOTP_KEY + GROWW_TOTP_SECRET (automated, long-lived secret)
  #   3. GROWW_ACCESS_TOKEN                (manual, expires daily 6 AM IST)
  class Auth
    TOKEN_ENDPOINT = "/v1/token/api/access"
    BASE_URL = "https://api.groww.in"
    OPEN_TIMEOUT = 10
    READ_TIMEOUT = 15
    FALLBACK_TOKEN_TTL = 3600 # if expiry omitted, refresh hourly, never assume forever

    attr_reader :token_expiry

    # http_poster.call(uri, headers, body) -> [status_int, body_string]
    def initialize(env: ENV, http_poster: nil, clock: -> { Time.now })
      @env = env
      @http_poster = http_poster
      @clock = clock
      @access_token = nil
      @token_expiry = nil
      @method = nil
    end

    def configured_method
      if present?("GROWW_API_KEY") && present?("GROWW_API_SECRET")
        :api_key
      elsif present?("GROWW_TOTP_KEY") && present?("GROWW_TOTP_SECRET")
        :totp
      elsif present?("GROWW_ACCESS_TOKEN")
        :manual
      end
    end

    def authenticate!
      case configured_method
      when :api_key then authenticate_approval!
      when :totp then authenticate_totp!
      when :manual
        @access_token = @env["GROWW_ACCESS_TOKEN"]
        @token_expiry = nil
        @method = :manual
        log "Authenticated with direct access token (manual; expires daily 6 AM IST)"
      else
        raise AuthError, "No credentials configured. Set GROWW_API_KEY + GROWW_API_SECRET " \
                         "(preferred, daily approval), or GROWW_TOTP_KEY + GROWW_TOTP_SECRET, " \
                         "or GROWW_ACCESS_TOKEN in the server .env file."
      end
      true
    end

    def token_valid?
      return false unless @access_token
      return true if @method == :manual && @token_expiry.nil?
      return false unless @token_expiry

      @clock.call < (@token_expiry - 300)
    end

    def ensure_token!
      authenticate! unless token_valid?
      @access_token
    end

    def invalidate!
      @access_token = nil
      @token_expiry = nil
    end

    def connected?
      !@access_token.nil?
    end

    private

    def present?(key)
      value = @env[key]
      !value.nil? && !value.to_s.empty?
    end

    def authenticate_totp!
      code = ROTP::TOTP.new(@env["GROWW_TOTP_SECRET"]).now
      result = post_token(@env["GROWW_TOTP_KEY"], { key_type: "totp", totp: code })
      store_token(result, :totp)
      log "Authenticated via TOTP (expires: #{@token_expiry})"
    end

    def authenticate_approval!
      timestamp = @clock.call.to_i.to_s
      checksum = Digest::SHA256.hexdigest("#{@env['GROWW_API_SECRET']}#{timestamp}")
      result = post_token(@env["GROWW_API_KEY"],
                          { key_type: "approval", checksum: checksum, timestamp: timestamp })
      store_token(result, :api_key)
      log "Authenticated via API Key approval (expires: #{@token_expiry})"
    end

    def store_token(result, method)
      token = result["token"] || result["access_token"]
      raise AuthError, "Token generation failed: response contained no token." unless token

      @access_token = token
      @method = method
      @token_expiry =
        if result["expiry"]
          begin
            Time.parse(result["expiry"].to_s)
          rescue ArgumentError
            @clock.call + FALLBACK_TOKEN_TTL
          end
        else
          @clock.call + FALLBACK_TOKEN_TTL
        end
    end

    def post_token(api_key, body)
      uri = URI("#{BASE_URL}#{TOKEN_ENDPOINT}")
      headers = {
        "Authorization" => "Bearer #{api_key}",
        "Content-Type" => "application/json",
        "X-API-VERSION" => "1.0",
      }
      status, response_body =
        if @http_poster
          @http_poster.call(uri, headers, body)
        else
          http = Net::HTTP.new(uri.host, uri.port)
          http.use_ssl = true
          http.open_timeout = OPEN_TIMEOUT
          http.read_timeout = READ_TIMEOUT
          request = Net::HTTP::Post.new(uri.path)
          headers.each { |k, v| request[k] = v }
          request.body = body.to_json
          response = http.request(request)
          [response.code.to_i, response.body.to_s]
        end

      unless (200..299).cover?(status.to_i)
        raise AuthError, "Token generation failed (#{status.to_i}). " \
                         "Response body withheld by redaction policy; " \
                         "check credentials/approval on Groww."
      end

      begin
        JSON.parse(response_body)
      rescue JSON::ParserError
        raise AuthError, "Token generation failed: non-JSON response from Groww."
      end
    end

    def log(message)
      $stderr.puts "[groww-mcp-hardened] #{message}"
    end
  end
end
