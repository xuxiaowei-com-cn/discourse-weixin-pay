# frozen_string_literal: true

require "json"
require "net/http"
require "uri"
require "base64"
require "zlib"

module ::DiscourseWeixinPay
  # 微信支付 API v3 的最小客户端：APP 下单、查单、关单、退款、退款查询。
  #
  # 每一次调用（成功或失败）都会写 discourse_weixin_pay_api_logs：请求 URL、请求与响应头、
  # 请求与响应原文、HTTP 状态、微信 Request-ID、耗时、错误码与错误信息。
  # 退款与退款查询还会把同样的请求/响应详情输出到 Discourse 应用日志，方便直接在日志里排查。
  class WechatApi
    OPEN_TIMEOUT = 5
    READ_TIMEOUT = 15
    REFUND_ACTIONS = %w[create_refund query_refund].freeze
    private_constant :REFUND_ACTIONS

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

      log_refund_request(log_attributes) if refund_action?(action)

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
      raw_body = response.body.to_s
      status = response.code.to_i
      request_id = response["request-id"].presence

      attributes =
        log_attributes.merge(
          response_status: status,
          response_headers: response_headers,
          wechat_request_id: request_id,
          duration_ms: duration,
        )

      response_body =
        begin
          decode_response_body(raw_body, response["content-encoding"])
        rescue Zlib::Error => e
          binary_body = base64_body_for_log(raw_body)
          message = "微信支付接口响应解压失败：#{e.class}: #{e.message}"
          write_log(
            attributes.merge(
              response_body: binary_body,
              error_code: "response_decode_error",
              error_message: message,
            ),
          )
          raise ApiError.new(
            message,
            code: "response_decode_error",
            http_status: status,
            response_body: binary_body,
          )
        end

      attributes = attributes.merge(response_body: response_body)
      parsed = parse_json(response_body)

      if status.between?(200, 299)
        if refund_action?(action) && parsed.nil?
          message = "微信支付接口返回 HTTP #{status}，但响应体不是有效的 JSON 对象"
          write_log(attributes.merge(error_code: "invalid_response", error_message: message))
          raise ApiError.new(
            message,
            code: "invalid_response",
            http_status: status,
            response_body: response_body,
          )
        end

        if refund_action?(action) && parsed &&
             parsed["status"].blank? && parsed["refund_status"].blank?
          message = "微信支付接口返回 HTTP #{status}，但响应缺少退款状态"
          write_log(attributes.merge(error_code: "invalid_response", error_message: message))
          raise ApiError.new(
            message,
            code: "invalid_response",
            http_status: status,
            response_body: response_body,
          )
        end

        write_log(attributes)
        parsed || {}
      else
        parsed ||= {}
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
        # Ruby 的 Net::HTTP 在未显式指定 Accept-Encoding 时会自动带 gzip 并尝试解压；
        # 个别微信网关返回的压缩标记与实际响应体不一致，会抛 Zlib::DataError。
        # 这里明确要求不压缩，并在收到响应后自行处理压缩头。
        "Accept-Encoding" => "identity",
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

    def decode_response_body(body, content_encoding)
      encoding = content_encoding.to_s.downcase
      return body if encoding.blank? || encoding == "identity"
      return "" if body.empty?

      decoded =
        case encoding
        when "gzip", "x-gzip"
          Zlib.gunzip(body)
        when "deflate"
          Zlib::Inflate.inflate(body)
        else
          body
        end
      decoded.dup.force_encoding(Encoding::UTF_8)
    rescue Zlib::DataError, Zlib::GzipFile::Error
      # 个别网关把未压缩的 JSON 标成 gzip / deflate：原始响应本身是 JSON 时按原文解析。
      if parse_json(body)
        Rails.logger.warn(
          "[discourse-weixin-pay] 微信支付接口响应的 Content-Encoding=#{encoding} 无法解压，按原始 JSON 处理",
        )
        return body.dup.force_encoding(Encoding::UTF_8)
      end

      raise
    end

    def base64_body_for_log(body)
      return "" if body.blank?

      "[base64] #{Base64.strict_encode64(body)}"
    rescue StandardError
      "[unavailable response body]"
    end

    def parse_json(body)
      return nil if body.blank?

      parsed = JSON.parse(body)
      parsed.is_a?(Hash) ? parsed : nil
    rescue JSON::ParserError, EncodingError
      nil
    end

    def elapsed_ms(started)
      ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round
    end

    def write_log(attributes)
      log_refund_response(attributes) if refund_action?(attributes[:action])
      ApiLog.create!(attributes)
    rescue StandardError => e
      Rails.logger.error(
        "[discourse-weixin-pay] 写入微信支付接口日志失败：#{e.class}: #{e.message}",
      )
    end

    def refund_action?(action)
      REFUND_ACTIONS.include?(action.to_s)
    end

    # 退款的同步请求：请求头过滤入站凭证（Authorization 仍完整保存在 api_logs 审计表）。
    def log_refund_request(attributes)
      payload = {
        action: attributes[:action],
        http_method: attributes[:http_method],
        request_url: attributes[:request_url],
        order_id: attributes[:order_id],
        refund_id: attributes[:refund_id],
        actor_user_id: attributes[:actor_user_id],
        actor_ip: attributes[:actor_ip],
        request_headers: RequestLog.sanitized_headers(attributes[:request_headers] || {}),
        request_body: attributes[:request_body],
      }.compact
      Rails.logger.info("[discourse-weixin-pay] 微信退款接口请求 #{JSON.generate(payload)}")
    rescue StandardError => e
      Rails.logger.error("[discourse-weixin-pay] 输出微信退款接口请求日志失败：#{e.class}: #{e.message}")
    end

    # 退款的同步响应（含网络异常 / 非 2xx）：状态、响应头、响应体、Request-ID、耗时与错误。
    def log_refund_response(attributes)
      payload = {
        action: attributes[:action],
        http_method: attributes[:http_method],
        request_url: attributes[:request_url],
        order_id: attributes[:order_id],
        refund_id: attributes[:refund_id],
        response_status: attributes[:response_status],
        response_headers: attributes[:response_headers],
        response_body: attributes[:response_body],
        wechat_request_id: attributes[:wechat_request_id],
        duration_ms: attributes[:duration_ms],
        error_code: attributes[:error_code],
        error_message: attributes[:error_message],
      }.compact
      Rails.logger.info("[discourse-weixin-pay] 微信退款接口响应 #{JSON.generate(payload)}")
    rescue StandardError => e
      Rails.logger.error("[discourse-weixin-pay] 输出微信退款接口响应日志失败：#{e.class}: #{e.message}")
    end
  end
end
