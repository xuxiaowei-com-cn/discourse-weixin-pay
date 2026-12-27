# frozen_string_literal: true

module ::DiscourseWeixinPay
  class Error < StandardError; end

  class ConfigurationError < Error; end

  class ApiError < Error
    attr_reader :code, :http_status, :response_body

    def initialize(message = nil, code: nil, http_status: nil, response_body: nil)
      @code = code
      @http_status = http_status
      @response_body = response_body
      super(message.presence || [code, "微信支付接口请求失败"].compact.join(": "))
    end
  end

  class SignatureError < Error; end
  class DecryptionError < Error; end
  class ValidationError < Error; end
  class ForbiddenError < Error; end

  class BlockedError < ValidationError
    attr_reader :reason

    def initialize(reason)
      @reason = reason.to_s
      super(@reason)
    end
  end
end
