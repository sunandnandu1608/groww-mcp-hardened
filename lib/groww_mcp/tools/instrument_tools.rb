# frozen_string_literal: true

require "mcp"

module GrowwMcp
  module Tools
    class SearchInstruments < GrowwMcp::BaseTool
      description "Search CASH equity instruments by name or symbol (local public CSV, cached privately). Limit 1..100."
      read_only_annotations!
      input_schema(
        properties: {
          query: { type: "string" },
          limit: { type: "integer", minimum: 1, maximum: 100 },
        },
        required: ["query"],
      )

      class << self
        def call(server_context:, query:, limit: 20)
          result = server_context[:client].search_instruments(query, limit: limit)
          return MCP::Tool::Response.new([{ type: "text", text: "No instruments matched." }]) if result.empty?

          format_response(result)
        rescue GrowwMcp::ApiError => e
          error_response(e)
        end
      end
    end

    class GetInstrumentDetail < GrowwMcp::BaseTool
      description "Get details for a CASH equity instrument (local public CSV)."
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
          result = server_context[:client].instrument_detail(trading_symbol, exchange: exchange, segment: "CASH")
          return MCP::Tool::Response.new([{ type: "text", text: "No instrument found." }]) if result.nil?

          format_response(result)
        rescue GrowwMcp::ApiError => e
          error_response(e)
        end
      end
    end

    class DownloadInstruments < GrowwMcp::BaseTool
      description "Fetch/refresh the public instruments CSV into the private cache; returns count and a small sample."
      read_only_annotations!
      input_schema(properties: {})

      class << self
        def call(server_context:)
          csv_data = server_context[:client].download_instruments
          lines = csv_data.lines
          sample = lines.first(21).join
          MCP::Tool::Response.new([{ type: "text",
                                     text: "Total instruments: #{[lines.length - 1, 0].max}\n\nSample (first 20 rows):\n#{sample}" }])
        rescue GrowwMcp::ApiError => e
          error_response(e)
        end
      end
    end
  end
end
