# frozen_string_literal: true

module GrowwMcp
  # Minimal .env loader with safe semantics:
  # - never overwrites variables already present in the real environment
  # - strips surrounding single/double quotes and an optional `export ` prefix
  # - looks in: $GROWW_MCP_ENV_FILE, ./.env, ~/.config/groww-mcp-hardened/.env
  #   (never relative to the gem/install root)
  module EnvLoader
    module_function

    def candidate_paths(env = ENV, home: Dir.home, cwd: Dir.pwd)
      paths = []
      paths << env["GROWW_MCP_ENV_FILE"] if env["GROWW_MCP_ENV_FILE"] && !env["GROWW_MCP_ENV_FILE"].empty?
      paths << File.join(cwd, ".env")
      paths << File.join(home, ".config", "groww-mcp-hardened", ".env") if home
      paths
    end

    def load!(env = ENV, home: Dir.home, cwd: Dir.pwd)
      path = candidate_paths(env, home: home, cwd: cwd).find { |p| p && File.file?(p) }
      return nil unless path

      parse_into(File.read(path), env)
      path
    end

    def parse_into(content, env)
      content.each_line do |line|
        line = line.strip
        next if line.empty? || line.start_with?("#")

        line = line.sub(/\Aexport\s+/, "")
        key, value = line.split("=", 2)
        next unless key && value

        key = key.strip
        next if key.empty? || env.key?(key) # real environment wins

        value = value.strip
        if value.length >= 2 &&
           ((value.start_with?('"') && value.end_with?('"')) ||
            (value.start_with?("'") && value.end_with?("'")))
          value = value[1...-1]
        end
        env[key] = value
      end
      env
    end
  end
end
