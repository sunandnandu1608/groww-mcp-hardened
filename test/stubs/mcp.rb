# frozen_string_literal: true

# Minimal MCP stub so tests run with plain Ruby, no gems, no network.
# Records description/input_schema/annotations for registry assertions.
module MCP
  class Tool
    class Response
      attr_reader :content

      def initialize(content)
        @content = content
      end

      def text
        content.map { |c| c[:text] || c["text"] }.join("\n")
      end
    end

    class << self
      def description(value = nil)
        @description = value if value
        @description
      end

      def input_schema(value = nil)
        @input_schema = value if value
        @input_schema
      end

      def annotations(value = nil)
        @annotations = value if value
        @annotations
      end
    end
  end

  class Server
    module Transports
      class StdioTransport
        def initialize(_server); end

        def open; end
      end
    end

    def initialize(**_kwargs); end
  end
end
