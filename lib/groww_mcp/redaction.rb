# frozen_string_literal: true

module GrowwMcp
  # Recursive redaction of account-identifier fields before data reaches an
  # AI client. Keys matching IDENTIFIER_KEY_PATTERN have their values
  # replaced, at any nesting depth, in Hashes and Arrays.
  #
  # Redacted key fragments (case-insensitive): ucc, account, client,
  # dp_id/dpid, bo_id/boid, demat, pan, aadhaar/aadhar, email, phone,
  # mobile, customer, user_id/userid.
  # Deliberately NOT redacted: trading_symbol, isin, quantity, prices,
  # balances/margins (needed for portfolio questions), order ids.
  module Redaction
    IDENTIFIER_KEY_PATTERN = /ucc|account|client|dp_?id|bo_?id|demat|\bpan\b|aadha+r|email|phone|mobile|customer|user_?id/i
    PLACEHOLDER = "[redacted]"

    module_function

    def redact(value)
      case value
      when Hash
        value.each_with_object({}) do |(key, val), out|
          out[key] = key.to_s.match?(IDENTIFIER_KEY_PATTERN) ? PLACEHOLDER : redact(val)
        end
      when Array
        value.map { |item| redact(item) }
      else
        value
      end
    end

    # Generic upstream-error message: status only, never the response body
    # (which can echo identifiers/tokens). Used for every non-2xx response.
    def api_error_message(status)
      "Groww API error (#{status.to_i}): request failed. " \
        "Response body withheld by read-only fork redaction policy."
    end
  end
end
