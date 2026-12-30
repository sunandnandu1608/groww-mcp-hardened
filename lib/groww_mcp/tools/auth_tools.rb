# frozen_string_literal: true

require "mcp"

module GrowwMcp
  module Tools
    class Authenticate < GrowwMcp::BaseTool
      description "Refresh the Groww access token using configured credentials. " \
                  "Read-only fork: this never returns or logs the token itself."
      read_only_annotations!
      input_schema(
        properties: {
          force: { type: "boolean", description: "Force re-authentication (default: false)" },
        },
      )

      class << self
        def call(server_context:, force: false)
          auth = server_context[:auth]
          if force || !auth.token_valid?
            auth.authenticate!
            MCP::Tool::Response.new([{ type: "text",
                                       text: "Authenticated. Token expiry: #{auth.token_expiry || 'unknown (manual token)'}." }])
          else
            MCP::Tool::Response.new([{ type: "text",
                                       text: "Token still valid (expires: #{auth.token_expiry})." }])
          end
        rescue GrowwMcp::AuthError => e
          error_response(e)
        end
      end
    end
  end
end
