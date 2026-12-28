# frozen_string_literal: true

module ::DiscourseWeixinPay
  class AdminController < ::Admin::AdminController
    requires_plugin PLUGIN_NAME

    around_action :log_refund_exchange, only: %i[create_refund retry_refund query_refund]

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

    def page
      respond_to do |format|
        format.html { render body: nil }
        format.json { raise Discourse::NotFound }
      end
    end

    def summary
      render json: {
               enabled: SiteSetting.weixin_pay_enabled,
               configured: Config.missing_settings.empty?,
               missing_settings: Config.missing_settings,
               counts: {
                 orders: Order.count,
                 paid_orders: Order.where.not(paid_at: nil).count,
                 notifications: Notification.count,
                 refunds: Refund.count,
                 client_reports: ClientReport.count,
                 api_logs: ApiLog.count,
                 grants: Grant.count,
                 failed_grants: Grant.where(status: "failed").count,
               },
               last_order_at: Serializers.iso(Order.maximum(:created_at)),
             }
    end

    def orders
      page, per_page = pagination
      scope = Order.includes(:user, :grant).recent_first

      q = params[:q].to_s.strip
      if q.present?
        pattern = "%#{sanitize_like(q)}%"
        search_sql = "out_trade_no ILIKE :q OR transaction_id ILIKE :q OR username ILIKE :q"
        bindings = { q: pattern }
        if (user_id = numeric_user_id(q))
          search_sql += " OR user_id = :user_id"
          bindings[:user_id] = user_id
        end
        scope = scope.where(search_sql, bindings)
      end

      scope = scope.where(status: params[:status]) if Order::STATUSES.include?(params[:status].to_s)
      if Order::REFUND_STATES.include?(params[:refund_state].to_s)
        scope = scope.where(refund_state: params[:refund_state])
      end
      scope = scope.where(user_id: params[:user_id].to_i) if params[:user_id].present?
      if params[:product_id].present?
        scope = scope.where(product_id: params[:product_id].to_i)
      end

      total = scope.count
      list = scope.offset((page - 1) * per_page).limit(per_page)

      render json: {
               orders: list.map { |order| Serializers.order_admin(order) },
               total: total,
               page: page,
               per_page: per_page,
             }
    end

    def order
      order =
        Order.includes(:user, :grant).find_by(out_trade_no: params[:out_trade_no].to_s)
      raise Discourse::NotFound if order.nil?

      render json: { order: Serializers.order_admin(order) }
    end

    def query_order
      order = find_order!
      OrderService.refresh_order!(
        order,
        context: {
          actor_user_id: current_user.id,
          actor_ip: RequestLog.remote_ip(request),
        },
      )
      render json: { order: Serializers.order_admin(order.reload) }
    end

    def close_order
      order = find_order!
      if order.paid_at.present?
        raise ValidationError, "已支付的订单不能关闭"
      end
      if !%w[created pending].include?(order.status)
        raise ValidationError, "当前订单状态不能关闭"
      end

      OrderService.close_order!(
        order,
        context: {
          actor_user_id: current_user.id,
          actor_ip: RequestLog.remote_ip(request),
        },
      )
      render json: { order: Serializers.order_admin(order.reload) }
    end

    def notifications
      page, per_page = pagination
      scope = Notification.order(created_at: :desc, id: :desc)

      q = params[:q].to_s.strip
      if q.present?
        pattern = "%#{sanitize_like(q)}%"
        search_sql =
          "notification_id ILIKE :q OR out_trade_no ILIKE :q OR out_refund_no ILIKE :q OR transaction_id ILIKE :q"
        bindings = { q: pattern }
        if (user_id = numeric_user_id(q))
          search_sql +=
            " OR order_id IN (SELECT id FROM discourse_weixin_pay_orders WHERE user_id = :user_id)" \
              " OR refund_id IN (SELECT id FROM discourse_weixin_pay_refunds WHERE user_id = :user_id)"
          bindings[:user_id] = user_id
        end
        scope = scope.where(search_sql, bindings)
      end
      scope = scope.where(event_type: params[:event_type]) if params[:event_type].present?
      if Notification::PROCESSING_STATUSES.include?(params[:processing_status].to_s)
        scope = scope.where(processing_status: params[:processing_status])
      end
      scope = scope.where(order_id: params[:order_id].to_i) if params[:order_id].present?
      scope = scope.where(refund_id: params[:refund_id].to_i) if params[:refund_id].present?

      total = scope.count
      list = scope.offset((page - 1) * per_page).limit(per_page)

      render json: {
               notifications: list.map { |row| Serializers.notification_brief(row) },
               total: total,
               page: page,
               per_page: per_page,
             }
    end

    def notification
      row = Notification.find_by(id: params[:id].to_i)
      raise Discourse::NotFound if row.nil?

      render json: { notification: Serializers.notification_admin(row) }
    end

    def refunds
      page, per_page = pagination
      scope = Refund.includes(:order).recent_first

      q = params[:q].to_s.strip
      if q.present?
        pattern = "%#{sanitize_like(q)}%"
        search_sql = "out_refund_no ILIKE :q OR out_trade_no ILIKE :q OR wechat_refund_id ILIKE :q"
        bindings = { q: pattern }
        if (user_id = numeric_user_id(q))
          search_sql += " OR user_id = :user_id"
          bindings[:user_id] = user_id
        end
        scope = scope.where(search_sql, bindings)
      end
      scope = scope.where(status: params[:status]) if Refund::STATUSES.include?(params[:status].to_s)
      scope = scope.where(order_id: params[:order_id].to_i) if params[:order_id].present?

      total = scope.count
      list = scope.offset((page - 1) * per_page).limit(per_page)

      render json: {
               refunds: list.map { |refund| Serializers.refund_admin(refund) },
               total: total,
               page: page,
               per_page: per_page,
             }
    end

    def create_refund
      order = find_order!

      previous_ids = Refund.where(order_id: order.id).pluck(:id)
      refund =
        RefundService.create_refund!(
          order: order,
          amount_refund: params[:amount_refund].to_i,
          reason: params[:reason].to_s,
          operator: current_user,
          operator_ip: RequestLog.remote_ip(request),
          operator_user_agent: RequestLog.user_agent(request),
          operator_headers: RequestLog.request_headers(request),
        )

      render json: {
               refund: Serializers.refund_admin(refund),
               order: Serializers.order_admin(order.reload),
             }
    rescue ApiError => e
      failed = Refund.where(order_id: order.id).where.not(id: previous_ids).order(id: :desc).first
      render json: {
               error: "wechat_api_error",
               code: e.code,
               message: e.message,
               refund: failed && Serializers.refund_admin(failed),
             },
             status: :bad_gateway
    end

    def retry_refund
      refund = find_refund!
      refund =
        RefundService.retry_refund!(
          refund,
          operator: current_user,
          operator_ip: RequestLog.remote_ip(request),
        )
      render json: {
               refund: Serializers.refund_admin(refund),
               order: Serializers.order_admin(refund.order.reload),
             }
    rescue ApiError => e
      render json: {
               error: "wechat_api_error",
               code: e.code,
               message: e.message,
               refund: Serializers.refund_admin(find_refund!),
             },
             status: :bad_gateway
    end

    def query_refund
      refund = find_refund!
      RefundService.query_refund!(
        refund,
        context: {
          actor_user_id: current_user.id,
          actor_ip: RequestLog.remote_ip(request),
        },
      )
      render json: {
               refund: Serializers.refund_admin(refund.reload),
               order: Serializers.order_admin(refund.order.reload),
             }
    end

    def client_reports
      page, per_page = pagination
      scope = ClientReport.includes(:user).order(created_at: :desc, id: :desc)
      q = params[:q].to_s.strip
      if q.present?
        search_sql = "out_trade_no ILIKE :q"
        bindings = { q: "%#{sanitize_like(q)}%" }
        if (user_id = numeric_user_id(q))
          search_sql += " OR user_id = :user_id"
          bindings[:user_id] = user_id
        end
        scope = scope.where(search_sql, bindings)
      end
      scope = scope.where(user_id: params[:user_id].to_i) if params[:user_id].present?
      scope = scope.where(order_id: params[:order_id].to_i) if params[:order_id].present?
      if ClientReport::RESULTS.include?(params[:result].to_s)
        scope = scope.where(result: params[:result])
      end

      total = scope.count
      list = scope.offset((page - 1) * per_page).limit(per_page)
      render json: {
               client_reports: list.map { |row| Serializers.client_report_admin(row) },
               total: total,
               page: page,
               per_page: per_page,
             }
    end

    def client_report
      report = ClientReport.find_by(id: params[:id].to_i)
      raise Discourse::NotFound if report.nil?

      render json: { client_report: Serializers.client_report_admin(report) }
    end

    def api_logs
      page, per_page = pagination
      scope = ApiLog.order(created_at: :desc, id: :desc)
      q = params[:q].to_s.strip
      if q.present?
        pattern = "%#{sanitize_like(q)}%"
        search_sql = "action ILIKE :q OR error_message ILIKE :q OR request_url ILIKE :q"
        bindings = { q: pattern }
        if (user_id = numeric_user_id(q))
          search_sql +=
            " OR actor_user_id = :user_id" \
              " OR order_id IN (SELECT id FROM discourse_weixin_pay_orders WHERE user_id = :user_id)" \
              " OR refund_id IN (SELECT id FROM discourse_weixin_pay_refunds WHERE user_id = :user_id)"
          bindings[:user_id] = user_id
        end
        scope = scope.where(search_sql, bindings)
      end
      scope = scope.where(action: params[:action]) if params[:action].present?
      scope = scope.where(order_id: params[:order_id].to_i) if params[:order_id].present?
      scope = scope.where(refund_id: params[:refund_id].to_i) if params[:refund_id].present?
      scope = scope.where.not(error_code: nil) if params[:errors_only].present?

      total = scope.count
      list = scope.offset((page - 1) * per_page).limit(per_page)
      render json: {
               api_logs: list.map { |row| Serializers.api_log_brief(row) },
               total: total,
               page: page,
               per_page: per_page,
             }
    end

    def api_log
      log = ApiLog.find_by(id: params[:id].to_i)
      raise Discourse::NotFound if log.nil?

      render json: { api_log: Serializers.api_log_admin(log) }
    end

    def products
      render json: { products: Product.order(:position, :id).map { |p| Serializers.product(p) } }
    end

    def groups
      list =
        Group
          .where("name IS NOT NULL")
          .order(:name)
          .limit(5000)
          .pluck(:name)
          .map(&:to_s)
          .reject(&:blank?)
      render json: { groups: list }
    end

    def create_product
      product = Product.new
      save_product_from_params!(product)
      render json: { product: Serializers.product(product) }, status: :created
    end

    def update_product
      product = Product.find_by(id: params[:id].to_i)
      raise Discourse::NotFound if product.nil?

      save_product_from_params!(product)
      render json: { product: Serializers.product(product) }
    end

    def retry_grant
      grant = Grant.find_by(id: params[:id].to_i)
      raise Discourse::NotFound if grant.nil?

      grant = GrantService.retry!(grant)
      render json: {
               grant: Serializers.grant_admin(grant),
               order: Serializers.order_admin(grant.order.reload),
             }
    end

    private

    # 管理员退款接口的请求参数、操作人、结果与异常都写进应用日志；响应里的完整 JSON 也保留。
    def log_refund_exchange
      action = action_name
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      write_refund_log(:info, "管理员退款请求") do
        {
          action: action,
          operator_id: current_user&.id,
          operator_username: current_user&.username,
          remote_ip: RequestLog.remote_ip(request),
          user_agent: RequestLog.user_agent(request),
          params:
            RequestLog.json_value(
              params.to_unsafe_h.except("controller", "action", "format"),
            ),
        }
      end

      begin
        yield
      rescue StandardError => e
        write_refund_log(:error, "管理员退款异常") do
          {
            action: action,
            error_class: e.class.name,
            error_message: e.message,
          }
        end
        raise
      end

      write_refund_log(:info, "管理员退款响应") do
        {
          action: action,
          status: response.status,
          body: response.body.to_s,
          duration_ms: elapsed_ms(started),
        }
      end
    end

    def write_refund_log(level, message)
      payload = yield
      Rails.logger.public_send(level, "[discourse-weixin-pay] #{message} #{JSON.generate(payload)}")
    rescue StandardError => e
      Rails.logger.error("[discourse-weixin-pay] 输出退款日志失败：#{e.class}: #{e.message}")
    end

    def elapsed_ms(started)
      ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round
    end

    def find_order!
      order =
        if params[:out_trade_no].present?
          Order.find_by(out_trade_no: params[:out_trade_no].to_s)
        else
          Order.find_by(id: params[:order_id].to_i)
        end
      raise Discourse::NotFound if order.nil?

      order
    end

    def find_refund!
      refund = Refund.find_by(id: params[:id].to_i)
      raise Discourse::NotFound if refund.nil?

      refund
    end

    def pagination
      page = [params[:page].to_i, 1].max
      per_page = params[:per_page].to_i
      per_page = 30 if per_page <= 0
      per_page = per_page.clamp(1, 100)
      [page, per_page]
    end

    def sanitize_like(value)
      ActiveRecord::Base.sanitize_sql_like(value.to_s)
    end

    def save_product_from_params!(product)
      if product.new_record? && params.key?(:code)
        product.code = params[:code].to_s.strip
      end

      if params.key?(:grant_group_name)
        name = params[:grant_group_name].to_s.strip
        if name.present?
          group = Group.where("LOWER(name) = ?", name.downcase).first
          if group.nil?
            raise ValidationError, "找不到名为 #{name} 的群组"
          end
          product.grant_group_name = group.name
        else
          product.grant_group_name = ""
        end
      end

      product.name = params[:name].to_s.strip if params.key?(:name)
      if params.key?(:description)
        product.description = params[:description].to_s.strip
      end
      if params.key?(:amount_total)
        product.amount_total = params[:amount_total].to_i
      end
      if params.key?(:currency)
        product.currency = params[:currency].to_s.strip
      end
      product.enabled = ActiveModel::Type::Boolean.new.cast(params[:enabled]) if params.key?(:enabled)
      product.position = params[:position].to_i if params.key?(:position)

      if !product.save
        raise ValidationError, product.errors.full_messages.join("；")
      end

      product
    end

    def numeric_user_id(value)
      value.to_s.match?(/\A\d+\z/) ? value.to_i : nil
    end
  end
end
