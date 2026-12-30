# frozen_string_literal: true

require "mcp"

# Read-only smart-order listing. Create/modify/cancel tools were deleted.
module GrowwMcp
  module Tools
    class GetSmartOrders < GrowwMcp::BaseTool
      description "List smart orders (GTT/OCO). Listing only; this server cannot create, modify, or cancel them."
      read_only_annotations!
      input_schema(
        properties: {
          smart_order_type: { type: "string", enum: %w[GTT OCO], description: "Filter (optional)" },
          page: { type: "integer", minimum: 0 },
          page_size: { type: "integer", minimum: 1, maximum: 100 },
        },
      )

      class << self
        def call(server_context:, smart_order_type: nil, page: nil, page_size: nil)
          page_size = [[page_size.to_i, 1].max, 100].min if page_size
          format_response(server_context[:client].smart_order_list(
                            smart_order_type: smart_order_type, page: page, page_size: page_size
                          ))
        rescue GrowwMcp::ApiError => e
          error_response(e)
        end
      end
    end
  end
end
