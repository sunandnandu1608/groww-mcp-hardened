# frozen_string_literal: true

require "mcp"

module GrowwMcp
  module Tools
    class GetHoldings < GrowwMcp::BaseTool
      description "Get current stock holdings (symbol, ISIN, quantity, average price). " \
                  "Account identifiers are redacted before returning."
      read_only_annotations!
      input_schema(properties: {})

      class << self
        def call(server_context:)
          format_response(server_context[:client].holdings)
        rescue GrowwMcp::ApiError => e
          error_response(e)
        end
      end
    end

    class GetPositions < GrowwMcp::BaseTool
      description "Get open CASH positions with unrealized P&L. (F&O is out of scope in this fork.)"
      read_only_annotations!
      input_schema(properties: {})

      class << self
        def call(server_context:)
          format_response(server_context[:client].positions(segment: "CASH"))
        rescue GrowwMcp::ApiError => e
          error_response(e)
        end
      end
    end

    class GetMargins < GrowwMcp::BaseTool
      description "Get available margin/funds details. Account identifiers are redacted."
      read_only_annotations!
      input_schema(properties: {})

      class << self
        def call(server_context:)
          format_response(server_context[:client].margins)
        rescue GrowwMcp::ApiError => e
          error_response(e)
        end
      end
    end

    class CalculateMargin < GrowwMcp::BaseTool
      description "Calculate required margin for hypothetical CNC delivery orders. " \
                  "Pure calculation only: this cannot and does not place any order."
      read_only_annotations!
      input_schema(
        properties: {
          orders: {
            type: "array",
            description: "Hypothetical orders to price (max 20). Product is forced to CNC, segment CASH.",
            items: {
              type: "object",
              properties: {
                trading_symbol: { type: "string" },
                transaction_type: { type: "string", enum: %w[BUY SELL] },
                quantity: { type: "integer", minimum: 1, maximum: 100_000 },
                price: { type: "number", minimum: 0, exclusiveMinimum: true },
                order_type: { type: "string", enum: %w[MARKET LIMIT SL SL_M] },
              },
              required: %w[trading_symbol transaction_type quantity order_type],
            },
          },
        },
        required: %w[orders],
      )

      class << self
        def call(server_context:, orders:)
          validated = validate!(orders)
          format_response(server_context[:client].calculate_margin(validated, segment: "CASH"))
        rescue GrowwMcp::ApiError => e
          error_response(e)
        end

        private

        def validate!(orders)
          list = Array(orders)
          raise GrowwMcp::ApiError, "orders must contain 1..20 items." unless (1..20).cover?(list.length)

          list.map do |order|
            o = order.transform_keys(&:to_s)
            qty = o["quantity"].to_i
            raise GrowwMcp::ApiError, "quantity must be 1..100000." unless (1..100_000).cover?(qty)
            unless %w[BUY SELL].include?(o["transaction_type"].to_s)
              raise GrowwMcp::ApiError, "transaction_type must be BUY or SELL."
            end
            unless %w[MARKET LIMIT SL SL_M].include?(o["order_type"].to_s)
              raise GrowwMcp::ApiError, "order_type must be MARKET, LIMIT, SL, or SL_M."
            end
            if o["price"] && o["price"].to_f <= 0
              raise GrowwMcp::ApiError, "price must be positive when given."
            end

            {
              trading_symbol: o["trading_symbol"].to_s,
              transaction_type: o["transaction_type"].to_s,
              quantity: qty,
              price: o["price"]&.to_f,
              order_type: o["order_type"].to_s,
              product: "CNC",
            }.compact
          end
        end
      end
    end
  end
end
