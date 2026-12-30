# frozen_string_literal: true

require "mcp"
require "json"
require_relative "redaction"

module GrowwMcp
  class BaseTool < MCP::Tool
    class << self
      # Annotate as read-only for MCP clients. Defensive across mcp gem
      # versions: snake_case hints are the ruby-sdk API; camelCase is tried
      # as a fallback; failure to annotate never blocks startup (the tools
      # are read-only by construction regardless of annotations).
      def read_only_annotations!
        return unless respond_to?(:annotations)

        begin
          annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true)
        rescue ArgumentError, NoMethodError, TypeError
          begin
            annotations(readOnlyHint: true, destructiveHint: false, idempotentHint: true)
          rescue StandardError
            nil
          end
        end
      end

      private

      def format_response(data)
        text = JSON.pretty_generate(Redaction.redact(data))
        MCP::Tool::Response.new([{ type: "text", text: text }])
      end

      def error_response(error)
        MCP::Tool::Response.new([{ type: "text", text: "Error: #{error.message}" }])
      end
    end
  end
end
