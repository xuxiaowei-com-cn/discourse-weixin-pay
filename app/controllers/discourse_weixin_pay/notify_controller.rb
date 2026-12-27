# frozen_string_literal: true

module ::DiscourseWeixinPay
  # 关闭插件时不能直接用 requires_plugin：它会抛 PluginDisabled，微信收不到 503 就不会按
  # 退避重试。这里由 ensure_plugin_enabled 明确回 503。
  # rubocop:disable Discourse/Plugins/CallRequiresPlugin
  class NotifyController < ::ActionController::Base
    skip_before_action :verify_authenticity_token, raise: false
    before_action :ensure_plugin_enabled

    def create
      status, body =
        NotificationService.process(
          headers: notification_headers,
          raw_body: request.raw_post.to_s,
          remote_ip: request.remote_ip.to_s,
        )

      if body.present?
        render plain: body, status: status, content_type: "application/json"
      else
        head status
      end
    end

    private

    def ensure_plugin_enabled
      return if SiteSetting.weixin_pay_enabled

      render json: { code: "FAIL", message: "weixin pay disabled" }, status: :service_unavailable
    end

    def notification_headers
      {
        "timestamp" => request.headers["Wechatpay-Timestamp"].to_s,
        "nonce" => request.headers["Wechatpay-Nonce"].to_s,
        "serial" => request.headers["Wechatpay-Serial"].to_s,
        "signature" => request.headers["Wechatpay-Signature"].to_s,
        "request_headers" => RequestLog.sanitized_headers(request.headers),
      }
    end
  end
  # rubocop:enable Discourse/Plugins/CallRequiresPlugin
end
