# frozen_string_literal: true

require "mcp"

module GrowwMcp
  module Tools
    module LiveDataErrors
      private

      def live_data_error(error)
        if error.is_a?(GrowwMcp::ForbiddenError)
          MCP::Tool::Response.new([{ type: "text",
                                     text: "Error: Live Data access denied. This requires the Groww Live Data subscription." }])
        else
          error_response(error)
        end
      end
    end

    class GetQuote < GrowwMcp::BaseTool
      extend LiveDataErrors
      description "Get live quote for a CASH equity (LTP, OHLC, bid/ask, volume). May require Groww Live Data subscription."
      read_only_annotations!
      input_schema(
        properties: {
          trading_symbol: { type: "string" },
          exchange: { type: "string", enum: %w[NSE BSE] },
        },
        required: ["trading_symbol"],
      )

      class << self
        def call(server_context:, trading_symbol:, exchange: "NSE")
          format_response(server_context[:client].quote(trading_symbol, exchange: exchange, segment: "CASH"))
        rescue GrowwMcp::ApiError => e
          live_data_error(e)
        end
      end
    end

    class GetLTP < GrowwMcp::BaseTool
      extend LiveDataErrors
      description "Get last traded price for up to 50 CASH symbols. May require Groww Live Data subscription."
      read_only_annotations!
      input_schema(
        properties: {
          symbols: { type: "array", items: { type: "string" }, maxItems: 50 },
          exchange: { type: "string", enum: %w[NSE BSE] },
        },
        required: ["symbols"],
      )

      class << self
        def call(server_context:, symbols:, exchange: "NSE")
          format_response(server_context[:client].ltp(symbols, exchange: exchange, segment: "CASH"))
        rescue GrowwMcp::ApiError => e
          live_data_error(e)
        end
      end
    end

    class GetOHLC < GrowwMcp::BaseTool
      extend LiveDataErrors
      description "Get OHLC for up to 50 CASH symbols. May require Groww Live Data subscription."
      read_only_annotations!
      input_schema(
        properties: {
          symbols: { type: "array", items: { type: "string" }, maxItems: 50 },
          exchange: { type: "string", enum: %w[NSE BSE] },
        },
        required: ["symbols"],
      )

      class << self
        def call(server_context:, symbols:, exchange: "NSE")
          format_response(server_context[:client].ohlc(symbols, exchange: exchange, segment: "CASH"))
        rescue GrowwMcp::ApiError => e
          live_data_error(e)
        end
      end
    end

    class GetHistoricalData < GrowwMcp::BaseTool
      extend LiveDataErrors
      description "Get historical candlestick data for a CASH equity. May require Groww Live Data subscription."
      read_only_annotations!
      input_schema(
        properties: {
          trading_symbol: { type: "string" },
          start_time: { type: %w[integer string], description: "'yyyy-MM-dd HH:mm:ss' or epoch" },
          end_time: { type: %w[integer string], description: "'yyyy-MM-dd HH:mm:ss' or epoch" },
          exchange: { type: "string", enum: %w[NSE BSE] },
          interval_in_minutes: { type: "integer", minimum: 1 },
        },
        required: %w[trading_symbol start_time end_time],
      )

      class << self
        def call(server_context:, trading_symbol:, start_time:, end_time:,
                 exchange: "NSE", interval_in_minutes: nil)
          format_response(server_context[:client].historical_candles(
                            trading_symbol, start_time, end_time,
                            exchange: exchange, segment: "CASH",
                            interval_in_minutes: interval_in_minutes
                          ))
        rescue GrowwMcp::ApiError => e
          live_data_error(e)
        end
      end
    end
  end
end
