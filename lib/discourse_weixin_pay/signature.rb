# frozen_string_literal: true

require "base64"
require "securerandom"

module ::DiscourseWeixinPay
  module Signature
    module_function

    # 微信支付 APIv3 请求签名串（第四行后面的换行也是签名串的一部分）。
    def request_message(method:, path:, timestamp:, nonce:, body:)
      "#{method.upcase}\n#{path}\n#{timestamp}\n#{nonce}\n#{body}\n"
    end

    # 生成调用微信支付 API 的 Authorization 头。
    def authorization_header(
      private_key:,
      mch_id:,
      serial_no:,
      method:,
      path:,
      body:,
      timestamp: Time.now.to_i.to_s,
      nonce: SecureRandom.hex(16)
    )
      message = request_message(method:, path:, timestamp:, nonce:, body:)
      signature =
        Base64.strict_encode64(private_key.sign(OpenSSL::Digest.new("SHA256"), message))

      "WECHATPAY2-SHA256-RSA2048 " \
        "mchid=\"#{mch_id}\",nonce_str=\"#{nonce}\",timestamp=\"#{timestamp}\"," \
        "serial_no=\"#{serial_no}\",signature=\"#{signature}\""
    end

    # 微信支付返回 APP 调起支付参数的签名串：appId / 时间戳 / nonceStr / prepay_id。
    def app_payment_message(app_id:, time_stamp:, nonce_str:, prepay_id:)
      "#{app_id}\n#{time_stamp}\n#{nonce_str}\n#{prepay_id}\n"
    end

    def app_payment_signature(private_key:, app_id:, time_stamp:, nonce_str:, prepay_id:)
      message =
        app_payment_message(app_id:, time_stamp:, nonce_str:, prepay_id:)
      Base64.strict_encode64(private_key.sign(OpenSSL::Digest.new("SHA256"), message))
    end

    # 回调验签串：时间戳 / 随机串 / 回调请求体原文，各自以 \n 结尾。
    def notification_message(timestamp:, nonce:, body:)
      "#{timestamp}\n#{nonce}\n#{body}\n"
    end

    def verify_notification(public_key:, timestamp:, nonce:, body:, signature:)
      message = notification_message(timestamp:, nonce:, body:)
      public_key.verify(
        OpenSSL::Digest.new("SHA256"),
        Base64.decode64(signature.to_s),
        message,
      )
    rescue OpenSSL::PKey::PKeyError, ArgumentError => e
      raise SignatureError, "微信支付回调签名校验失败：#{e.message}"
    end

    def timestamp_valid?(timestamp, now: Time.now.to_i, tolerance: Config::TIMESTAMP_TOLERANCE_SECONDS)
      value = Integer(timestamp.to_s, 10)
      (now - value).abs <= tolerance
    rescue ArgumentError, TypeError
      false
    end
  end
end
