# frozen_string_literal: true

module ::DiscourseWeixinPay
  # 支付成功、发放、重新发放、退款成功时，由 Discourse 系统账号给用户发私信。
  # 每个事件由各自的站点设置开关控制；发送失败只记日志，不影响订单 / 发放 / 退款结果。
  module UserMessageService
    module_function

    def payment_succeeded(order)
      return false if order.nil?
      return false if !SiteSetting.weixin_pay_pm_on_paid

      deliver(
        order.user,
        "weixin_pay_payment_success",
        "order=#{order.id}",
        product_name: product_name(order),
        amount_text: Serializers.money_text(order.amount_total),
        out_trade_no: order.out_trade_no,
        escape_markdown_params: %i[product_name],
      )
    end

    def grant_succeeded(grant, regrant: false)
      return false if grant.nil?

      order = grant.order
      return false if order.nil?

      if regrant
        return false if !SiteSetting.weixin_pay_pm_on_regrant

        type = "weixin_pay_regrant_success"
      else
        return false if !SiteSetting.weixin_pay_pm_on_grant

        type = "weixin_pay_grant_success"
      end

      deliver(
        grant.user,
        type,
        "grant=#{grant.id}",
        product_name: product_name(order),
        group_name: grant.group_name,
        out_trade_no: order.out_trade_no,
        escape_markdown_params: %i[product_name group_name],
      )
    end

    def refund_succeeded(refund)
      return false if refund.nil?
      return false if !SiteSetting.weixin_pay_pm_on_refund

      order = refund.order
      return false if order.nil?

      deliver(
        refund.user,
        "weixin_pay_refund_success",
        "refund=#{refund.id}",
        product_name: product_name(order),
        refund_reason_text: refund.reason.to_s.strip.presence || "—",
        amount_refund_text: Serializers.money_text(refund.amount_refund),
        refunded_total_text: Serializers.money_text(order.refunded_amount),
        amount_total_text: Serializers.money_text(order.amount_total),
        out_trade_no: order.out_trade_no,
        out_refund_no: refund.out_refund_no,
        escape_markdown_params: %i[product_name refund_reason],
      )
    end

    def deliver(user, type, context, **params)
      return false if user.nil? || user.username.blank?

      ::SystemMessage.create_from_system_user(user, type, params)
      true
    rescue StandardError => e
      Rails.logger.error(
        "[discourse-weixin-pay] 发送用户私信失败 type=#{type} #{context}: #{e.class}: #{e.message}",
      )
      false
    end

    def product_name(order)
      order.product&.name.presence || order.description.presence || order.product_code.to_s
    end
  end
end
