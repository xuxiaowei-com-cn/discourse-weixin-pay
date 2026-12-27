# frozen_string_literal: true

require "json"
require "net/http"
require "uri"

module ::DiscourseWeixinPay
  # 微信支付 API v3 的最小客户端：APP 下单、查单、关单、退款、退款查询。
  #
  # 每一次调用（成功或失败）都会写 discourse_weixin_pay_api_logs：请求 URL、请求与响应头、
  # 请求与响应原文、HTTP 状态、微信 Request-ID、耗时、错误码与错误信息。
  class WechatApi
    OPEN_TIMEOUT = 5
    READ_TIMEOUT = 15

    def self.create_app_order(order, payer_client_ip:, device_id: nil, context: {})
      new.create_app_order(
        order,
        payer_client_ip: payer_client_ip,
        device_id: device_id,
        context: context,
      )
    end

    def self.query_order(order, context: {})
      new.query_order(order, context: context)
    end

    def self.close_order(order, context: {})
      new.close_order(order, context: context)
    end

    def self.create_refund(refund, context: {})
      new.create_refund(refund, context: context)
    end

    def self.query_refund(refund, context: {})
      new.query_refund(refund, context: context)
    end

    def self.format_time(time)
      time.in_time_zone("Asia/Shanghai").strftime("%Y-%m-%dT%H:%M:%S%:z")
    end

    def create_app_order(order, payer_client_ip:, device_id: nil, context: {})
      scene_info = { payer_client_ip: payer_client_ip.to_s }
      scene_info[:device_id] = device_id.to_s if device_id.present?

      body = {
        appid: order.appid.presence || Config.app_id,
        mchid: order.mchid.presence || Config.mch_id,
        description: order.description,
        out_trade_no: order.out_trade_no,
        time_expire: order.time_expire ? self.class.format_time(order.time_expire) : nil,
        attach: order.attach.presence,
        notify_url: Config.notify_url,
        amount: { total: order.amount_total, currency: order.currency },
        scene_info: scene_info,
      }.compact

      execute(
        action: "app_order",
        http_method: "POST",
        path: "/v3/pay/transactions/app",
        body: body,
        order: order,
        context: context,
      )
    end

    def query_order(order, context: {})
      mchid = order.mchid.presence || Config.mch_id
      path =
        "/v3/pay/transactions/out-trade-no/#{escape(order.out_trade_no)}?mchid=#{escape(mchid)}"

      execute(
        action: "query_order",
        http_method: "GET",
        path: path,
        order: order,
        context: context,
      )
    end

    def close_order(order, context: {})
      path = "/v3/pay/transactions/out-trade-no/#{escape(order.out_trade_no)}/close"
      mchid = order.mchid.presence || Config.mch_id

      execute(
        action: "close_order",
        http_method: "POST",
        path: path,
        body: { mchid: mchid },
        order: order,
        context: context,
      )
    end

    def create_refund(refund, context: {})
      body = {
        transaction_id: refund.transaction_id,
        out_refund_no: refund.out_refund_no,
        reason: refund.reason.presence,
        notify_url: Config.notify_url,
        amount: {
          refund: refund.amount_refund,
          total: refund.amount_total,
          currency: refund.currency.presence || "CNY",
        },
      }.compact

      execute(
        action: "create_refund",
        http_method: "POST",
        path: "/v3/refund/domestic/refunds",
        body: body,
        order: refund.order,
        refund: refund,
        context: context,
      )
    end

    def query_refund(refund, context: {})
      execute(
        action: "query_refund",
        http_method: "GET",
        path: "/v3/refund/domestic/refunds/#{escape(refund.out_refund_no)}",
        order: refund.order,
        refund: refund,
        context: context,
      )
    end

    private

    def escape(value)
      URI.encode_www_form_component(value.to_s)
    end

    def execute(action:, http_method:, path:, body: nil, order: nil, refund: nil, context: {})
      Config.assert_configured!

      method = http_method.to_s.upcase
      payload = body.nil? ? nil : JSON.generate(body)
      request_headers = build_request_headers(method:, path:, payload:)

      log_attributes = {
        action: action,
        http_method: method,
        request_url: "#{Config::API_BASE_URL}#{path}",
        request_headers: request_headers,
        request_body: payload,
        order_id: order&.id,
        refund_id: refund&.id,
        actor_user_id: context[:actor_user_id],
        actor_ip: context[:actor_ip],
      }

      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      response =
        begin
          perform_http(method, path, request_headers, payload)
        rescue StandardError => e
          duration = elapsed_ms(started)
          write_log(
            log_attributes.merge(
              duration_ms: duration,
              error_code: "network_error",
              error_message: "#{e.class}: #{e.message}",
            ),
          )
          raise ApiError.new(
            "请求微信支付接口失败：#{e.message}",
            code: "network_error",
            response_body: nil,
          )
        end

      duration = elapsed_ms(started)
      response_headers = response.each_header.to_h
      response_body = response.body.to_s
      parsed = parse_json(response_body)
      status = response.code.to_i
      request_id = response["request-id"].presence

      attributes =
        log_attributes.merge(
          response_status: status,
          response_headers: response_headers,
          response_body: response_body,
          wechat_request_id: request_id,
          duration_ms: duration,
        )

      if status.between?(200, 299)
        write_log(attributes)
        parsed || {}
      else
        code = parsed["code"].presence || "HTTP_#{status}"
        message =
          parsed["message"].presence || parsed["detail"].presence ||
            "微信支付接口返回 HTTP #{status}"
        write_log(attributes.merge(error_code: code, error_message: message))
        raise ApiError.new(
          message,
          code: code,
          http_status: status,
          response_body: response_body,
        )
      end
    end

    def build_request_headers(method:, path:, payload:)
      timestamp = Time.now.to_i.to_s
      nonce = SecureRandom.hex(16)
      authorization =
        Signature.authorization_header(
          private_key: Config.merchant_private_key,
          mch_id: Config.mch_id,
          serial_no: Config.merchant_serial_no,
          method: method,
          path: path,
          body: payload.to_s,
          timestamp: timestamp,
          nonce: nonce,
        )

      headers = {
        "Authorization" => authorization,
        "Accept" => "application/json",
        "User-Agent" => "discourse-weixin-pay/0.1.0",
      }
      headers["Content-Type"] = "application/json" if payload
      headers
    end

    def perform_http(method, path, headers, payload)
      uri = URI("#{Config::API_BASE_URL}#{path}")
      http = FinalDestination::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == "https"
      http.open_timeout = OPEN_TIMEOUT
      http.read_timeout = READ_TIMEOUT
      http.write_timeout = READ_TIMEOUT if http.respond_to?(:write_timeout=)

      request =
        if method == "GET"
          FinalDestination::HTTP::Get.new(uri.request_uri)
        else
          FinalDestination::HTTP::Post.new(uri.request_uri)
        end
      headers.each { |name, value| request[name] = value }
      request.body = payload if payload
      http.request(request)
    end

    def parse_json(body)
      return {} if body.blank?

      parsed = JSON.parse(body)
      parsed.is_a?(Hash) ? parsed : {}
    rescue JSON::ParserError
      {}
    end

    def elapsed_ms(started)
      ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round
    end

    def write_log(attributes)
      ApiLog.create!(attributes)
    rescue StandardError => e
      Rails.logger.error(
        "[discourse-weixin-pay] 写入微信支付接口日志失败：#{e.class}: #{e.message}",
      )
    end
  end
end
