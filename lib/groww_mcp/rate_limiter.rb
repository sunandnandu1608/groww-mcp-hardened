# frozen_string_literal: true

module GrowwMcp
  # Simple minimum-interval rate limiter for read requests.
  # Default 0.25s between requests (4/sec), well under Groww's published
  # non-trading/live-data limits. Clock and sleeper are injectable for tests.
  class RateLimiter
    def initialize(min_interval: 0.25, clock: -> { Time.now }, sleeper: ->(s) { sleep(s) })
      @min_interval = min_interval.to_f
      @clock = clock
      @sleeper = sleeper
      @last_at = nil
      @mutex = Mutex.new
    end

    def throttle!
      return if @min_interval <= 0

      @mutex.synchronize do
        now = @clock.call
        if @last_at
          wait = @min_interval - (now - @last_at)
          if wait.positive?
            @sleeper.call(wait)
            now = @clock.call
          end
        end
        @last_at = now
      end
    end
  end
end
