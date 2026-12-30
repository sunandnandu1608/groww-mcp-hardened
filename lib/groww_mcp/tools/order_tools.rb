# frozen_string_literal: true

require "mcp"

# Read-only order queries. Place/modify/cancel tools were deleted in this
# fork; there is no way to mutate an order through this server.
module GrowwMcp
  module Tools
    class GetOrders < GrowwMcp::BaseTool
      description "List CASH orders with status, prices, quantities, and timestamps."
      read_only_annotations!
      input_schema(
        properties: {
          page: { type: "integer", minimum: 0, description: "Page number (optional)" },
          page_size: { type: "integer", minimum: 1, maximum: 100, description: "Orders per page (optional)" },
        },
      )

      class << self
        def call(server_context:, page: nil, page_size: nil)
          page_size = [[page_size.to_i, 1].max, 100].min if page_size
          format_response(server_context[:client].order_list(segment: "CASH", page: page, page_size: page_size))
        rescue GrowwMcp::ApiError => e
          error_response(e)
        end
      end
    end

    class GetOrderDetail < GrowwMcp::BaseTool
      description "Get detailed status of a specific CASH order by Groww order ID."
      read_only_annotations!
      input_schema(
        properties: { order_id: { type: "string", description: "Groww order ID" } },
        required: ["order_id"],
      )

      class << self
        def call(server_context:, order_id:)
          format_response(server_context[:client].order_detail(order_id, segment: "CASH"))
        rescue GrowwMcp::ApiError => e
          error_response(e)
        end
      end
    end

    class GetOrderTrades < GrowwMcp::BaseTool
      description "Get trade executions (fills) for a specific CASH order."
      read_only_annotations!
      input_schema(
        properties: { order_id: { type: "string", description: "Groww order ID" } },
        required: ["order_id"],
      )

      class << self
        def call(server_context:, order_id:)
          format_response(server_context[:client].order_trades(order_id, segment: "CASH"))
        rescue GrowwMcp::ApiError => e
          error_response(e)
        end
      end
    end
  end
end
