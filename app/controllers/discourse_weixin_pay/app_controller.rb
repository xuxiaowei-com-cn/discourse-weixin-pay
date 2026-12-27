# frozen_string_literal: true

module ::DiscourseWeixinPay
  class AppController < ::ApplicationController
    requires_plugin PLUGIN_NAME

    before_action :ensure_logged_in

    rescue_from BlockedError do |e|
      render json: { error: "blocked", reason: e.reason, message: e.message }, status: :unprocessable_content
    end

    rescue_from ValidationError do |e|
      render json: { error: "validation_failed", message: e.message }, status: :unprocessable_content
    end

    rescue_from ForbiddenError do |e|
      render json: { error: "forbidden", message: e.message }, status: :forbidden
    end

    rescue_from ConfigurationError do |e|
      Rails.logger.error("[discourse-weixin-pay] 配置错误：#{e.message}")
      render json: { error: "weixin_pay_not_configured", message: e.message }, status: :service_unavailable
    end

    rescue_from ApiError do |e|
      render json: {
               error: "wechat_api_error",
               code: e.code,
               message: e.message,
             },
             status: :bad_gateway
    end

    def products
      products = Product.ordered_enabled
      render json: {
               enabled: SiteSetting.weixin_pay_enabled,
               products: products.map { |product| Serializers.product_for_app(product) },
             }
    end

    def orders
      page, per_page = pagination
      scope = Order.where(user_id: current_user.id).recent_first
      total = scope.count
      list = scope.offset((page - 1) * per_page).limit(per_page)

      render json: {
               orders: list.map { |order| Serializers.order_for_app(order) },
               total: total,
               page: page,
               per_page: per_page,
             }
    end

    def order
      order = find_own_order!
      render json: order_payload(order)
    end

    def create_order
      rate_limit!("weixin_pay_create_order", 20, 1.minute)

      product =
        Product.ordered_enabled.find_by(code: params[:product_code].to_s.strip)
      raise BlockedError.new("product_unavailable") if product.nil?

      environment =
        RequestLog.parse_json_object(
          params[:client_environment].presence || params[:environment],
        )

      request_body =
        RequestLog.json_value(
          params.to_unsafe_h.except("controller", "action", "format"),
        )

      order =
        OrderService.create_order!(
          user: current_user,
          product: product,
          environment: environment,
          client_ip: RequestLog.remote_ip(request),
          user_agent: RequestLog.user_agent(request),
          request_headers: RequestLog.request_headers(request),
          request_body: request_body,
        )

      render json: {
               order: Serializers.order_for_app(order),
               wechat_pay: OrderService.payment_params(order),
             }
    end

    def refresh_order
      rate_limit!("weixin_pay_refresh_order", 60, 1.minute)

      order = find_own_order!

      if order.paid?
        GrantService.fulfill(order) if !order.fully_refunded?
      else
        OrderService.refresh_order!(
          order,
          context: {
            actor_user_id: current_user.id,
            actor_ip: RequestLog.remote_ip(request),
          },
        )
      end

      render json: order_payload(order.reload)
    end

    def report_order
      rate_limit!("weixin_pay_report_order", 60, 1.minute)

      order = find_own_order!
      raw_payload =
        RequestLog.parse_json_object(params[:raw_payload].presence || params[:payload])
      err_code = parse_err_code(params[:err_code])

      result = params[:result].to_s
      result = raw_payload["result"].to_s if result.blank?
      result = result_from_err_code(err_code, result)

      report =
        ClientReport.create!(
          user_id: current_user.id,
          order_id: order.id,
          out_trade_no: order.out_trade_no,
          result: result,
          err_code: err_code,
          err_str: params[:err_str].to_s.presence,
          raw_payload: raw_payload,
          client_ip: RequestLog.remote_ip(request),
          user_agent: RequestLog.user_agent(request),
          request_headers: RequestLog.request_headers(request),
        )

      render json: {
               ok: true,
               report: {
                 id: report.id,
                 result: report.result,
               },
               order: Serializers.order_for_app(order),
             }
    end

    def entitlement
      orders =
        Order
          .where(user_id: current_user.id)
          .where.not(paid_at: nil)
          .where.not(refund_state: "full")
          .includes(:grant, :product)
          .order(id: :desc)

      items =
        orders.map do |order|
          grant = order.grant
          {
            product_code: order.product_code,
            out_trade_no: order.out_trade_no,
            paid_at: Serializers.iso(order.paid_at),
            group_name: grant&.group_name.presence || order.product&.grant_group_name,
            grant_status: grant&.status,
            group_added_at: Serializers.iso(grant&.group_added_at),
            expires_at: Serializers.iso(grant&.expires_at),
          }
        end

      render json: {
               granted: items.any?,
               entitlements: items,
             }
    end

    private

    def find_own_order!
      order =
        Order.where(user_id: current_user.id).find_by(out_trade_no: params[:out_trade_no].to_s)
      raise Discourse::NotFound if order.nil?

      order
    end

    def order_payload(order)
      payload = { order: Serializers.order_for_app(order) }
      if order.status == "pending" && order.prepay_id.present?
        payload[:wechat_pay] = OrderService.payment_params(order)
      end
      payload
    end

    def pagination
      page = [params[:page].to_i, 1].max
      per_page = params[:per_page].to_i
      per_page = 20 if per_page <= 0
      per_page = per_page.clamp(1, 100)
      [page, per_page]
    end

    def rate_limit!(key, count, period)
      RateLimiter.new(current_user, key, count, period).performed!
    end

    def parse_err_code(value)
      return nil if value.blank?

      Integer(value)
    rescue ArgumentError, TypeError
      nil
    end

    def result_from_err_code(err_code, result)
      return result if ClientReport::RESULTS.include?(result)
      return "unknown" if err_code.nil?

      case err_code
      when 0
        "success"
      when -2
        "cancelled"
      else
        "failed"
      end
    end
  end
end
