# frozen_string_literal: true

module ::DiscourseWeixinPay
  # 创建订单（微信 APP 下单）、查单、按微信交易结果更新订单与发放权益。
  module OrderService
    module_function

    def create_order!(
      user:,
      product:,
      environment: {},
      client_ip:,
      user_agent: "",
      request_headers: {},
      request_body: {}
    )
      ensure_enabled!
      raise BlockedError.new("product_disabled") if product.nil? || !product.enabled

      env = normalize_environment(environment)
      ensure_environment_allowed!(env)
      ensure_not_already_purchased!(user.id, product.id)

      existing = reusable_pending_order(user.id, product)
      return existing if existing

      now = Time.zone.now
      order =
        Order.new(
          user_id: user.id,
          username: user.username,
          appid: Config.app_id,
          mchid: Config.mch_id,
          product_id: product.id,
          product_code: product.code,
          out_trade_no: generate_out_trade_no,
          description: product.description,
          amount_total: product.amount_total,
          currency: product.currency,
          status: "created",
          time_expire: now + Config.order_expire_seconds,
          attach: product.code,
          client_ip: client_ip,
          user_agent: user_agent.to_s,
          request_headers: request_headers || {},
          request_body: request_body || {},
          client_platform: env["platform"].to_s[0, 16].presence,
          client_channel: env["channel"].to_s[0, 32].presence,
          client_environment: env,
        )
      order.save!

      device_id = env["device_id"].to_s
      device_id = nil if device_id.blank?

      begin
        response =
          WechatApi.create_app_order(
            order,
            payer_client_ip: client_ip,
            device_id: device_id&.slice(0, 32),
            context: { actor_user_id: user.id, actor_ip: client_ip },
          )
        prepay_id = response["prepay_id"].to_s
        if prepay_id.blank?
          raise ApiError.new("微信 APP 下单响应缺少 prepay_id", code: "invalid_response")
        end

        order.update!(prepay_id: prepay_id, status: "pending", trade_state: "NOTPAY")
        order
      rescue StandardError => e
        order.update!(
          status: "failed",
          trade_state_desc: "#{e.class}: #{e.message}".truncate(256),
        )
        raise
      end
    end

    # 返回给 APP 的微信 APP 调起支付参数（字段名与微信 OpenSDK 参数对应，snake_case）。
    def payment_params(order)
      time_stamp = Time.now.to_i.to_s
      nonce_str = SecureRandom.hex(16)
      signature =
        Signature.app_payment_signature(
          private_key: Config.merchant_private_key,
          app_id: order.appid,
          time_stamp: time_stamp,
          nonce_str: nonce_str,
          prepay_id: order.prepay_id,
        )

      {
        "app_id" => order.appid,
        "partner_id" => order.mchid,
        "prepay_id" => order.prepay_id,
        "package_value" => "Sign=WXPay",
        "nonce_str" => nonce_str,
        "time_stamp" => time_stamp,
        "sign" => signature,
      }
    end

    # 主动向微信查单，把结果同步到本地订单；支付成功时与通知走同一条状态/权益链路。
    def refresh_order!(order, context: {})
      tx = WechatApi.query_order(order, context: context)
      apply_transaction!(order, tx, source: "query")
      order.reload
    end

    def close_order!(order, context: {})
      return order if order.status == "closed"

      WechatApi.close_order(order, context: context)
      order.update!(status: "closed", trade_state: "CLOSED", closed_at: Time.zone.now)
      order
    end

    # 用微信交易对象（payment 通知解密后的 resource，或查单接口的响应）更新订单。
    # trade_state = SUCCESS 才置 paid；金额 / appid / mchid / 订单号任何一项不一致都拒绝。
    def apply_transaction!(order, tx, source:, notification: nil)
      state = tx["trade_state"].to_s
      raise ValidationError, "微信交易对象缺少 trade_state" if state.blank?

      success = state == "SUCCESS"
      now = Time.zone.now
      payment_succeeded = false

      Order.transaction do
        order.lock!
        was_paid = order.paid?
        attributes = {
          trade_state: state,
          trade_state_desc: tx["trade_state_desc"].to_s[0, 256].presence,
        }

        if success
          validate_transaction!(order, tx)

          success_time = parse_wechat_time(tx["success_time"]) || now
          attributes.merge!(
            status: "paid",
            transaction_id: tx["transaction_id"],
            payer_openid: tx.dig("payer", "openid").to_s.presence,
            bank_type: tx["bank_type"].to_s.presence,
            amount_payer_total: tx.dig("amount", "payer_total"),
            paid_at: order.paid_at || success_time,
            notified_at: notification ? (order.notified_at || now) : order.notified_at,
            closed_at: nil,
          )
        elsif state == "CLOSED" && order.status != "paid"
          attributes[:status] = "closed"
          attributes[:closed_at] = order.closed_at || now
        end

        payment_succeeded = success && !was_paid
        order.update!(attributes)
      end

      UserMessageService.payment_succeeded(order) if payment_succeeded

      if success && !order.fully_refunded?
        GrantService.fulfill(order)
      end

      order.reload
    end

    # 给通知处理器用：金额、商户号等要与本订单 / 当前商户配置一致。
    def validate_transaction!(order, tx)
      expected_mchid = order.mchid.presence || Config.mch_id
      expected_appid = order.appid.presence || Config.app_id

      raise ValidationError, "mchid 不一致" if tx["mchid"].to_s != expected_mchid.to_s
      raise ValidationError, "appid 不一致" if tx["appid"].to_s != expected_appid.to_s

      if tx["out_trade_no"].to_s != order.out_trade_no
        raise ValidationError, "out_trade_no 不一致"
      end

      if tx["trade_type"].present? && tx["trade_type"].to_s != "APP"
        raise ValidationError, "trade_type 不是 APP"
      end

      amount = tx["amount"] || {}
      if amount["total"].to_i != order.amount_total.to_i
        raise ValidationError, "金额不一致（通知 #{amount["total"].inspect}，订单 #{order.amount_total}）"
      end
      if amount["currency"].present? && amount["currency"].to_s != order.currency.to_s
        raise ValidationError, "币种不一致"
      end

      if tx["transaction_id"].blank?
        raise ValidationError, "缺少微信支付订单号 transaction_id"
      end
      if order.transaction_id.present? && order.transaction_id != tx["transaction_id"]
        raise ValidationError, "transaction_id 与已记录的不一致"
      end
    end

    def validate_refund_transaction!(refund, tx)
      raise ValidationError, "mchid 不一致" if tx["mchid"].to_s != refund.order.mchid.to_s
      if tx["out_trade_no"].present? && tx["out_trade_no"].to_s != refund.out_trade_no
        raise ValidationError, "out_trade_no 不一致"
      end
      if tx["transaction_id"].present? && tx["transaction_id"].to_s != refund.transaction_id
        raise ValidationError, "transaction_id 不一致"
      end
    end

    def parse_wechat_time(value)
      return nil if value.blank?

      Time.zone.parse(value.to_s)
    rescue ArgumentError
      nil
    end

    def refundable_amount(order)
      reserved =
        order
          .refunds
          .where(status: %w[pending processing success abnormal])
          .sum(:amount_refund)
      [order.amount_total - reserved, 0].max
    end

    def recompute_refund_state!(order)
      refunds = order.refunds.reload
      successful = refunds.select { |r| r.status == "success" }.sum(&:amount_refund)
      in_flight = refunds.any? { |r| %w[pending processing abnormal].include?(r.status) }

      state =
        if successful >= order.amount_total
          "full"
        elsif in_flight
          "processing"
        elsif successful.positive?
          "partial"
        else
          "none"
        end

      order.update_columns(refunded_amount: successful, refund_state: state, updated_at: Time.zone.now)
      order
    end

    def ensure_enabled!
      raise BlockedError.new("plugin_disabled") if !SiteSetting.weixin_pay_enabled
    end

    def ensure_not_already_purchased!(user_id, product_id)
      paid =
        Order
          .where(user_id: user_id, product_id: product_id)
          .where.not(paid_at: nil)
          .where.not(refund_state: "full")
          .exists?
      raise BlockedError.new("already_purchased") if paid
    end

    # 被 APP 环境规则禁止的环境：Google Play、华为安卓、华为鸿蒙、iOS。
    # 这里只信 APP 上报的值，用于记录 + 误用兜底；不能当成安全边界。
    def ensure_environment_allowed!(environment)
      platform = environment["platform"].to_s.downcase
      channel = environment["channel"].to_s.downcase
      installer = environment["installer"].to_s.downcase
      manufacturer = environment["manufacturer"].to_s.downcase
      brand = environment["brand"].to_s.downcase

      raise BlockedError.new("ios") if platform == "ios"
      raise BlockedError.new("harmonyos") if platform == "harmonyos"

      if channel == "google_play" || installer == "com.android.vending"
        raise BlockedError.new("google_play")
      end

      if channel == "huawei_app_gallery" || manufacturer.include?("huawei") ||
           brand.include?("huawei")
        raise BlockedError.new("huawei_android")
      end
    end

    private

    def reusable_pending_order(user_id, product)
      Order
        .where(
          user_id: user_id,
          product_id: product.id,
          status: "pending",
          amount_total: product.amount_total,
          currency: product.currency,
        )
        .where.not(prepay_id: nil)
        .where("time_expire > ?", Time.zone.now)
        .order(id: :desc)
        .first
    end

    def generate_out_trade_no
      100.times do
        candidate =
          "WXP#{Time.zone.now.strftime("%Y%m%d%H%M%S")}#{SecureRandom.hex(6).upcase}"
        return candidate if !Order.exists?(out_trade_no: candidate)
      end
      raise "无法生成唯一的商户订单号"
    end

    def normalize_environment(value)
      raw = RequestLog.parse_json_object(value)
      raw.each_with_object({}) do |(key, entry), result|
        next if key.to_s.length > 64

        result[key.to_s] =
          case entry
          when String
            entry[0, 512]
          when Numeric, TrueClass, FalseClass, NilClass
            entry
          when Hash, Array
            entry.to_json[0, 2048]
          end
      end
    end

    # module_function 的默认可见性会被上面的 private 改掉；这 3 个是模块内部调用
    # 的辅助方法，也同样需要作为模块方法暴露，否则会出现 undefined method。
    module_function :reusable_pending_order, :generate_out_trade_no, :normalize_environment
  end
end
