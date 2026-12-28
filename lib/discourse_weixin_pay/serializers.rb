# frozen_string_literal: true

module ::DiscourseWeixinPay
  module Serializers
    module_function

    def iso(time)
      time&.utc&.iso8601
    end

    def money_text(cents)
      format("¥%.2f", cents.to_i / 100.0)
    end

    def time_field(record, name)
      iso(record.public_send(name))
    end

    def product(product)
      {
        id: product.id,
        code: product.code,
        name: product.name,
        description: product.description,
        amount_total: product.amount_total,
        amount_text: money_text(product.amount_total),
        currency: product.currency,
        grant_group_name: product.grant_group_name,
        enabled: product.enabled,
        position: product.position,
        created_at: iso(product.created_at),
        updated_at: iso(product.updated_at),
      }
    end

    def product_for_app(product)
      {
        code: product.code,
        name: product.name,
        description: product.description,
        amount_total: product.amount_total,
        amount_text: money_text(product.amount_total),
        currency: product.currency,
        position: product.position,
        grant_group_name: product.grant_group_name,
      }
    end

    def grant_brief(grant)
      return nil if grant.nil?

      {
        status: grant.status,
        group_name: grant.group_name,
        granted_at: iso(grant.granted_at),
        group_added_at: iso(grant.group_added_at),
        revoked_at: iso(grant.revoked_at),
        last_error: grant.last_error,
      }
    end

    def grant_admin(grant)
      return nil if grant.nil?

      grant_brief(grant).merge(
        id: grant.id,
        user_id: grant.user_id,
        order_id: grant.order_id,
        product_id: grant.product_id,
        product_code: grant.product_code,
        was_group_member_before: grant.was_group_member_before,
        expires_at: iso(grant.expires_at),
        attempts: grant.attempts,
        revoke_reason: grant.revoke_reason,
        revoked_by_refund_id: grant.revoked_by_refund_id,
        created_at: iso(grant.created_at),
        updated_at: iso(grant.updated_at),
      )
    end

    # APP 能看到的订单：不包含审计用的 IP / 请求头 / 环境。
    def order_for_app(order)
      {
        out_trade_no: order.out_trade_no,
        product_code: order.product_code,
        description: order.description,
        amount_total: order.amount_total,
        amount_text: money_text(order.amount_total),
        currency: order.currency,
        status: order.status,
        paid: order.paid?,
        trade_state: order.trade_state,
        trade_state_desc: order.trade_state_desc,
        transaction_id: order.transaction_id,
        paid_at: iso(order.paid_at),
        time_expire: iso(order.time_expire),
        refund_state: order.refund_state,
        refunded_amount: order.refunded_amount,
        refunded_amount_text: money_text(order.refunded_amount),
        grant: grant_brief(order.grant),
        created_at: iso(order.created_at),
        updated_at: iso(order.updated_at),
      }
    end

    def order_admin(order)
      order_for_app(order).merge(
        id: order.id,
        refundable_amount: OrderService.refundable_amount(order),
        user_id: order.user_id,
        username: order.user&.username || order.username,
        appid: order.appid,
        mchid: order.mchid,
        product_id: order.product_id,
        prepay_id: order.prepay_id,
        notified_at: iso(order.notified_at),
        closed_at: iso(order.closed_at),
        payer_openid: order.payer_openid,
        bank_type: order.bank_type,
        amount_payer_total: order.amount_payer_total,
        attach: order.attach,
        client_ip: order.client_ip.to_s,
        user_agent: order.user_agent,
        request_headers: RequestLog.sanitized_headers(order.request_headers),
        request_body: order.request_body,
        client_platform: order.client_platform,
        client_channel: order.client_channel,
        client_environment: order.client_environment,
        grant: grant_admin(order.grant),
        created_at: iso(order.created_at),
        updated_at: iso(order.updated_at),
      )
    end

    def refund_admin(refund)
      {
        id: refund.id,
        order_id: refund.order_id,
        user_id: refund.user_id,
        out_trade_no: refund.out_trade_no,
        transaction_id: refund.transaction_id,
        out_refund_no: refund.out_refund_no,
        wechat_refund_id: refund.wechat_refund_id,
        status: refund.status,
        amount_refund: refund.amount_refund,
        amount_refund_text: money_text(refund.amount_refund),
        amount_total: refund.amount_total,
        amount_total_text: money_text(refund.amount_total),
        amount_payer_refund: refund.amount_payer_refund,
        currency: refund.currency,
        reason: refund.reason,
        funds_account: refund.funds_account,
        channel: refund.channel,
        user_received_account: refund.user_received_account,
        success_time: iso(refund.success_time),
        error_code: refund.error_code,
        error_message: refund.error_message,
        operator_id: refund.operator_id,
        operator_username: refund.operator_username,
        operator_ip: refund.operator_ip.to_s,
        operator_user_agent: refund.operator_user_agent,
        operator_headers: RequestLog.sanitized_headers(refund.operator_headers),
        created_at: iso(refund.created_at),
        updated_at: iso(refund.updated_at),
        order_out_trade_no: refund.order&.out_trade_no,
      }
    end

    def notification_brief(notification)
      {
        id: notification.id,
        notification_id: notification.notification_id,
        event_type: notification.event_type,
        summary: notification.summary,
        processing_status: notification.processing_status,
        processing_error: notification.processing_error,
        order_id: notification.order_id,
        refund_id: notification.refund_id,
        out_trade_no: notification.out_trade_no,
        transaction_id: notification.transaction_id,
        out_refund_no: notification.out_refund_no,
        wechat_refund_id: notification.wechat_refund_id,
        trade_state: notification.trade_state,
        refund_status: notification.refund_status,
        signature_valid: notification.signature_valid,
        decryption_valid: notification.decryption_valid,
        response_status: notification.response_status,
        remote_ip: notification.remote_ip.to_s,
        success_time: iso(notification.success_time),
        created_at: iso(notification.created_at),
        processed_at: iso(notification.processed_at),
      }
    end

    def notification_admin(notification)
      notification_brief(notification).merge(
        appid: notification.appid,
        mchid: notification.mchid,
        resource_type: notification.resource_type,
        resource_original_type: notification.resource_original_type,
        resource_algorithm: notification.resource_algorithm,
        wechat_created_at: iso(notification.wechat_created_at),
        header_timestamp: notification.header_timestamp,
        header_nonce: notification.header_nonce,
        header_serial: notification.header_serial,
        header_signature: notification.header_signature,
        raw_body: notification.raw_body,
        resource_ciphertext: notification.resource_ciphertext,
        resource_nonce: notification.resource_nonce,
        resource_associated_data: notification.resource_associated_data,
        decrypted_body: notification.decrypted_body,
        decrypted_payload: notification.decrypted_payload,
        request_headers: RequestLog.sanitized_headers(notification.request_headers),
        response_body: notification.response_body,
      )
    end

    def client_report_admin(report)
      {
        id: report.id,
        user_id: report.user_id,
        username: report.user&.username,
        order_id: report.order_id,
        out_trade_no: report.out_trade_no,
        result: report.result,
        err_code: report.err_code,
        err_str: report.err_str,
        raw_payload: report.raw_payload,
        client_ip: report.client_ip.to_s,
        user_agent: report.user_agent,
        request_headers: RequestLog.sanitized_headers(report.request_headers),
        created_at: iso(report.created_at),
        updated_at: iso(report.updated_at),
      }
    end

    def api_log_brief(log)
      {
        id: log.id,
        action: log.action,
        http_method: log.http_method,
        request_url: log.request_url,
        response_status: log.response_status,
        wechat_request_id: log.wechat_request_id,
        error_code: log.error_code,
        error_message: log.error_message,
        duration_ms: log.duration_ms,
        order_id: log.order_id,
        refund_id: log.refund_id,
        actor_user_id: log.actor_user_id,
        actor_ip: log.actor_ip.to_s,
        created_at: iso(log.created_at),
      }
    end

    def api_log_admin(log)
      api_log_brief(log).merge(
        request_headers: log.request_headers,
        request_body: log.request_body,
        response_headers: log.response_headers,
        response_body: log.response_body,
        updated_at: iso(log.updated_at),
      )
    end
  end
end
