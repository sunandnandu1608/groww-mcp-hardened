# frozen_string_literal: true

module ROTP
  class TOTP
    def initialize(secret)
      @secret = secret
    end

    def now
      "123456"
    end
  end
end
