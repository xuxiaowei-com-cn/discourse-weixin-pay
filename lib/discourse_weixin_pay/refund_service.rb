# frozen_string_literal: true

module ::DiscourseWeixinPay
  # 管理员退款的创建、重试、查询，以及退款结果（同步响应 / 异步通知）的落库。
  module RefundService
    module_function

    def create_refund!(
      order:,
      amount_refund:,
      reason:,
      operator:,
      operator_ip:,
      operator_user_agent: "",
      operator_headers: {}
    )
      ensure_admin!(operator)
      ensure_refundable_order!(order)

      amount = amount_refund.to_i
      raise ValidationError, "退款金额必须大于 0" if amount <= 0

      remaining = OrderService.refundable_amount(order)
      if amount > remaining
        raise ValidationError, "退款金额超过可退金额（最多 #{remaining} 分）"
      end

      reason_text = reason.to_s.strip
      raise ValidationError, "退款原因不能超过 80 个字符" if reason_text.length > 80

      raise ValidationError, "订单缺少微信支付订单号" if order.transaction_id.blank?

      refund =
        Refund.create!(
          order_id: order.id,
          user_id: order.user_id,
          operator_id: operator.id,
          operator_username: operator.username,
          out_refund_no: generate_out_refund_no,
          out_trade_no: order.out_trade_no,
          transaction_id: order.transaction_id,
          status: "pending",
          amount_refund: amount,
          amount_total: order.amount_total,
          currency: order.currency,
          reason: reason_text.presence,
          operator_ip: operator_ip,
          operator_user_agent: operator_user_agent.to_s,
          operator_headers: operator_headers || {},
        )

      call_create_refund!(refund, context: context_for(operator, operator_ip))
      refund.reload
    end

    # 失败重试必须沿用原来的 out_refund_no，避免微信侧已经受理后重复退款。
    def retry_refund!(refund, operator:, operator_ip:)
      ensure_admin!(operator)
      if %w[failed pending].exclude?(refund.status)
        raise ValidationError, "当前退款状态不能重试（只能重试 pending / failed）"
      end

      refund.update!(status: "pending", error_code: nil, error_message: nil)
      call_create_refund!(refund, context: context_for(operator, operator_ip))
      refund.reload
    end

    def query_refund!(refund, context: {})
      data = WechatApi.query_refund(refund, context: context)
      apply_refund_result!(refund, data)
      refund.reload
    end

    def call_create_refund!(refund, context:)
      response = WechatApi.create_refund(refund, context: context)
      apply_refund_result!(refund, response)
      refund
    rescue StandardError => e
      attributes = { error_message: e.message.to_s }
      if e.is_a?(ApiError)
        attributes[:error_code] = e.code.to_s[0, 64]
      end
      if ambiguous_refund_create_error?(e)
        # 微信可能已经受理了退款，只是同步响应丢失 / 网关返回 5xx。这里不能直接判失败：
        # 异步通知稍后会把退款置为 success；在那之前保留 pending，订单随 pending 显示退款中。
        refund.update!(attributes.merge(status: "pending"))
        OrderService.recompute_refund_state!(refund.order)
        Rails.logger.warn(
          "[discourse-weixin-pay] 退款同步结果不确定，等待微信通知确认 refund=#{refund.id}: #{e.class}: #{e.message}",
        )
        return refund
      end

      refund.update!(attributes.merge(status: "failed"))
      raise
    end

    # 连接错误 / 超时 / 3xx / 408 / 5xx，或已收到 2xx 但响应无法解码或缺少退款状态时，
    # 无法判断退款请求是否已被受理，按待确认处理，等待通知或查询。
    def ambiguous_refund_create_error?(error)
      return false if !error.is_a?(ApiError)

      status = error.http_status.to_i
      status == 0 || status == 408 || status >= 500 || status.between?(200, 399)
    end

    # 退款申请响应与退款结果通知的字段基本一致（通知里 status 叫 refund_status）。
    def apply_refund_result!(refund, data)
      order = refund.order
      status = (data["status"].presence || data["refund_status"].presence).to_s.downcase
      raise ValidationError, "退款结果缺少 status" if status.blank?
      raise ValidationError, "未知退款状态 #{status}" if !Refund::STATUSES.include?(status)

      validate_refund_result!(refund, data)

      attributes = { status: status }
      attributes[:wechat_refund_id] = data["refund_id"].to_s if data["refund_id"].present?
      attributes[:channel] = data["channel"].to_s[0, 32] if data["channel"].present?
      if data["user_received_account"].present?
        attributes[:user_received_account] =
          data["user_received_account"].to_s[0, 64]
      end
      attributes[:funds_account] = data["funds_account"].to_s[0, 32] if data["funds_account"].present?

      amount = data["amount"] || {}
      if amount["payer_refund"].present?
        attributes[:amount_payer_refund] = amount["payer_refund"].to_i
      end

      if data["success_time"].present?
        parsed = OrderService.parse_wechat_time(data["success_time"])
        attributes[:success_time] = parsed if parsed
      end

      if status == "success"
        attributes[:success_time] ||= Time.zone.now
        attributes[:error_code] = nil
        attributes[:error_message] = nil
      end

      previous_status = nil
      refund.with_lock do
        previous_status = refund.status
        refund.update!(attributes)
        OrderService.recompute_refund_state!(order)
        if status == "success" && order.fully_refunded?
          GrantService.revoke_for_full_refund(refund)
        end
      end

      if status == "success" && previous_status != "success"
        UserMessageService.refund_succeeded(refund)
      end
      refund
    end

    def validate_refund_result!(refund, data)
      order = refund.order

      if data["mchid"].present? && data["mchid"].to_s != order.mchid.to_s
        raise ValidationError, "退款结果 mchid 不一致"
      end
      if data["out_refund_no"].present? && data["out_refund_no"].to_s != refund.out_refund_no
        raise ValidationError, "退款结果 out_refund_no 不一致"
      end
      if data["out_trade_no"].present? && data["out_trade_no"].to_s != refund.out_trade_no
        raise ValidationError, "退款结果 out_trade_no 不一致"
      end
      if data["transaction_id"].present? && data["transaction_id"].to_s != refund.transaction_id
        raise ValidationError, "退款结果 transaction_id 不一致"
      end

      amount = data["amount"] || {}
      if amount["refund"].present? && amount["refund"].to_i != refund.amount_refund
        raise ValidationError, "退款金额不一致（结果 #{amount["refund"].inspect}，退款单 #{refund.amount_refund}）"
      end
      if amount["total"].present? && amount["total"].to_i != refund.amount_total
        raise ValidationError, "原订单金额不一致"
      end
    end

    def ensure_admin!(operator)
      raise ForbiddenError, "只有管理员可以操作退款" if operator.nil? || !operator.admin?
    end

    def ensure_refundable_order!(order)
      if order.paid_at.blank? || order.transaction_id.blank?
        raise ValidationError, "订单尚未支付，不能退款"
      end
      raise ValidationError, "订单已全额退款" if order.fully_refunded?
    end

    def context_for(operator, ip)
      { actor_user_id: operator&.id, actor_ip: ip }
    end

    def generate_out_refund_no
      100.times do
        candidate =
          "WXR#{Time.zone.now.strftime("%Y%m%d%H%M%S")}#{SecureRandom.hex(8).upcase}"
        return candidate if !Refund.exists?(out_refund_no: candidate)
      end
      raise "无法生成唯一的商户退款单号"
    end
  end
end
