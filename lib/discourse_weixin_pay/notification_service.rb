# frozen_string_literal: true

require "base64"

module ::DiscourseWeixinPay
  # 微信支付异步通知：先落原文，再验签、解密，最后按事件类型更新订单 / 退款。
  #
  # 每次 HTTP 回调都新建一条 notification（包括微信的重试与重复通知），
  # 不因为 notification_id 相同而丢弃任何一次原文。
  module NotificationService
    module_function

    # headers 是 NotifyController 整理好的：
    #   timestamp / nonce / serial / signature / request_headers
    # 返回 [http_status, response_body]。
    def process(headers:, raw_body:, remote_ip:)
      headers = (headers || {}).to_h.transform_keys(&:to_s)
      body = raw_body.to_s

      notification =
        Notification.create!(
          raw_body: body,
          request_headers: headers["request_headers"] || {},
          remote_ip: remote_ip.to_s.presence,
          header_timestamp: headers["timestamp"].to_s[0, 32],
          header_nonce: headers["nonce"].to_s[0, 64],
          header_serial: headers["serial"].to_s[0, 64],
          header_signature: headers["signature"].to_s,
          processing_status: "received",
        )

      parsed = parse_json(body)
      if parsed.nil?
        return complete(
          notification,
          400,
          failure_body("请求体不是合法的 JSON 对象"),
          "failed",
          "请求体不是合法的 JSON 对象",
        )
      end

      assign_envelope(notification, parsed)
      notification.save!

      missing =
        %w[timestamp nonce serial signature].select do |name|
          headers[name].to_s.blank?
        end
      if missing.present?
        return complete(
          notification,
          401,
          failure_body("缺少微信支付签名头"),
          "failed",
          "缺少签名头：#{missing.join(", ")}",
        )
      end

      unless Signature.timestamp_valid?(headers["timestamp"])
        notification.update!(signature_valid: false)
        return complete(
          notification,
          401,
          failure_body("回调时间戳超出允许范围"),
          "failed",
          "Wechatpay-Timestamp 超出允许范围",
        )
      end

      begin
        public_key = Config.verification_public_key(headers["serial"])
        if public_key.nil?
          notification.update!(signature_valid: false)
          return complete(
            notification,
            401,
            failure_body("未找到匹配的微信支付验签公钥或平台证书"),
            "failed",
            "Wechatpay-Serial=#{headers["serial"]} 没有匹配的验签公钥/平台证书",
          )
        end

        valid =
          Signature.verify_notification(
            public_key: public_key,
            timestamp: headers["timestamp"],
            nonce: headers["nonce"],
            body: body,
            signature: headers["signature"],
          )
        unless valid
          notification.update!(signature_valid: false)
          return complete(
            notification,
            401,
            failure_body("微信支付回调签名验证失败"),
            "failed",
            "微信支付回调签名验证失败",
          )
        end
        notification.update!(signature_valid: true)
      rescue SignatureError, ConfigurationError => e
        notification.update!(signature_valid: false) if notification.signature_valid.nil?
        return complete(
          notification,
          401,
          failure_body(e.message),
          "failed",
          e.message,
        )
      end

      resource = parsed["resource"]
      unless resource.is_a?(Hash)
        return complete(
          notification,
          400,
          failure_body("通知缺少 resource"),
          "failed",
          "通知缺少 resource",
        )
      end

      unless resource["algorithm"].to_s == "AEAD_AES_256_GCM"
        return complete(
          notification,
          400,
          failure_body("不支持的加密算法"),
          "failed",
          "不支持的 resource.algorithm：#{resource["algorithm"].inspect}",
        )
      end

      begin
        plaintext = decrypt_resource(resource)
        payload = parse_json(plaintext)
        raise DecryptionError, "解密后的内容不是 JSON 对象" if payload.nil?
      rescue DecryptionError, ConfigurationError => e
        notification.update!(decryption_valid: false)
        return complete(
          notification,
          500,
          failure_body("通知解密失败"),
          "failed",
          e.message,
        )
      end

      notification.update!(
        decryption_valid: true,
        decrypted_body: plaintext,
        decrypted_payload: payload,
      )
      assign_payload(notification, payload)
      notification.save!

      dispatch(notification, payload)
    rescue StandardError => e
      Rails.logger.error(
        "[discourse-weixin-pay] 处理微信支付通知失败：#{e.class}: #{e.message}",
      )
      begin
        if defined?(notification) && notification&.persisted?
          complete(
            notification,
            500,
            failure_body("处理微信支付通知时发生内部错误"),
            "failed",
            "#{e.class}: #{e.message}",
          )
        else
          [500, failure_body("处理微信支付通知时发生内部错误")]
        end
      rescue StandardError
        [500, failure_body("处理微信支付通知时发生内部错误")]
      end
    end

    def dispatch(notification, payload)
      event = notification.event_type.to_s

      if event == "TRANSACTION.SUCCESS"
        process_payment(notification, payload)
      elsif event.start_with?("REFUND.")
        process_refund(notification, payload)
      else
        complete(notification, 200, "", "ignored", "未处理的通知类型：#{event}")
      end
    end

    def process_payment(notification, payload)
      if notification.resource_original_type.present? &&
           notification.resource_original_type != "transaction"
        return complete(
          notification,
          200,
          "",
          "failed",
          "TRANSACTION.SUCCESS 的 resource.original_type 不是 transaction",
        )
      end

      if payload["trade_state"].to_s != "SUCCESS"
        return complete(
          notification,
          200,
          "",
          "failed",
          "TRANSACTION.SUCCESS 的 trade_state 不是 SUCCESS",
        )
      end

      order = Order.find_by(out_trade_no: payload["out_trade_no"].to_s)
      if order.nil?
        return complete(
          notification,
          200,
          "",
          "ignored",
          "找不到 out_trade_no=#{payload["out_trade_no"]} 的订单",
        )
      end

      notification.update_columns(order_id: order.id)
      was_paid = order.paid?

      begin
        OrderService.apply_transaction!(
          order,
          payload,
          source: "notification",
          notification: notification,
        )
        complete(notification, 200, "", was_paid ? "duplicate" : "processed", nil)
      rescue ValidationError => e
        complete(notification, 200, "", "failed", e.message)
      end
    end

    def process_refund(notification, payload)
      event = notification.event_type.to_s
      expected_status =
        {
          "REFUND.SUCCESS" => "SUCCESS",
          "REFUND.ABNORMAL" => "ABNORMAL",
          "REFUND.CLOSED" => "CLOSED",
        }[event]

      if notification.resource_original_type.present? &&
           notification.resource_original_type != "refund"
        return complete(
          notification,
          200,
          "",
          "failed",
          "#{event} 的 resource.original_type 不是 refund",
        )
      end
      if expected_status && payload["refund_status"].to_s != expected_status
        return complete(
          notification,
          200,
          "",
          "failed",
          "#{event} 的 refund_status 是 #{payload["refund_status"].inspect}",
        )
      end

      refund = Refund.find_by(out_refund_no: payload["out_refund_no"].to_s)
      if refund.nil?
        return complete(
          notification,
          200,
          "",
          "ignored",
          "找不到 out_refund_no=#{payload["out_refund_no"]} 的退款单",
        )
      end

      notification.update_columns(order_id: refund.order_id, refund_id: refund.id)
      before_status = refund.status

      begin
        RefundService.apply_refund_result!(refund, payload)
        changed = refund.reload.status != before_status
        complete(notification, 200, "", changed ? "processed" : "duplicate", nil)
      rescue ValidationError => e
        complete(notification, 200, "", "failed", e.message)
      end
    end

    def assign_envelope(notification, parsed)
      resource = parsed["resource"].is_a?(Hash) ? parsed["resource"] : {}

      notification.assign_attributes(
        notification_id: parsed["id"].to_s[0, 64].presence,
        event_type: parsed["event_type"].to_s[0, 64].presence,
        summary: parsed["summary"].to_s[0, 128].presence,
        wechat_created_at: OrderService.parse_wechat_time(parsed["create_time"]),
        resource_type: parsed["resource_type"].to_s[0, 32].presence,
        resource_original_type: resource["original_type"].to_s[0, 32].presence,
        resource_algorithm: resource["algorithm"].to_s[0, 32].presence,
        resource_ciphertext: resource["ciphertext"].to_s.presence,
        resource_nonce: resource["nonce"].to_s[0, 64].presence,
        resource_associated_data: resource["associated_data"].to_s[0, 64].presence,
      )
    end

    def assign_payload(notification, payload)
      notification.assign_attributes(
        appid: payload["appid"].to_s[0, 32].presence,
        mchid: payload["mchid"].to_s[0, 32].presence,
        out_trade_no: payload["out_trade_no"].to_s[0, 32].presence,
        transaction_id: payload["transaction_id"].to_s[0, 32].presence,
        out_refund_no: payload["out_refund_no"].to_s[0, 64].presence,
        wechat_refund_id: payload["refund_id"].to_s[0, 32].presence,
        trade_type: payload["trade_type"].to_s[0, 16].presence,
        trade_state: payload["trade_state"].to_s[0, 32].presence,
        refund_status: payload["refund_status"].to_s[0, 32].presence,
        success_time: OrderService.parse_wechat_time(payload["success_time"]),
      )
    end

    def decrypt_resource(resource)
      ciphertext = Base64.decode64(resource["ciphertext"].to_s)
      raise DecryptionError, "密文为空" if ciphertext.blank?
      raise DecryptionError, "密文长度不足" if ciphertext.bytesize <= 16

      cipher = OpenSSL::Cipher.new("aes-256-gcm")
      cipher.decrypt
      cipher.key = Config.api_v3_key
      cipher.iv = resource["nonce"].to_s
      cipher.auth_tag = ciphertext.byteslice(-16, 16)
      cipher.auth_data = resource["associated_data"].to_s

      cipher.update(ciphertext.byteslice(0, ciphertext.bytesize - 16)) + cipher.final
    rescue OpenSSL::Cipher::CipherError => e
      raise DecryptionError, "AES-256-GCM 解密失败：#{e.message}"
    end

    def parse_json(text)
      return nil if text.to_s.strip.empty?

      parsed = JSON.parse(text.to_s)
      parsed.is_a?(Hash) ? parsed : nil
    rescue JSON::ParserError
      nil
    end

    def failure_body(message)
      JSON.generate({ code: "FAIL", message: message.to_s[0, 256] })
    end

    def complete(notification, http_status, body, processing_status, error)
      notification.update_columns(
        processing_status: processing_status,
        processing_error: error.to_s.presence&.truncate(2000),
        response_status: http_status,
        response_body: body.to_s,
        processed_at: Time.zone.now,
        updated_at: Time.zone.now,
      )
      log_refund_notification(notification, http_status, body, processing_status, error)
      [http_status, body.to_s]
    end

    # 微信退款通知的完整记录：收到的请求头与原文、解密后的内容、处理结果与回给微信的响应。
    def log_refund_notification(notification, http_status, body, processing_status, error)
      return if !notification.event_type.to_s.start_with?("REFUND.")

      payload = {
        notification_id: notification.id,
        wechat_notification_id: notification.notification_id,
        event_type: notification.event_type,
        request_headers: notification.request_headers,
        raw_body: notification.raw_body,
        decrypted_body: notification.decrypted_body,
        decrypted_payload: notification.decrypted_payload,
        processing_status: processing_status,
        response_status: http_status,
        response_body: body.to_s,
        error: error.to_s.presence,
      }.compact
      Rails.logger.info("[discourse-weixin-pay] 微信退款通知 #{JSON.generate(payload)}")
    rescue StandardError => e
      Rails.logger.error("[discourse-weixin-pay] 输出微信退款通知日志失败：#{e.class}: #{e.message}")
    end
  end
end
