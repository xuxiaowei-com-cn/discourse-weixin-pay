# frozen_string_literal: true

module ::DiscourseWeixinPay
  # 把 HTTP 请求信息整理成可以写进审计表的 JSON。
  module RequestLog
    module_function

    # 不把这些入站凭证写进审计表（User-Api-Key 是用户 API Key，Cookie 是浏览器会话）。
    SENSITIVE_HEADER =
      /\A(?:user-api-key|api-key|api-username|authorization|cookie|x-csrf-token|x-xsrf-token|proxy-authorization)\z/i

    # Rack env 会混进 rack.* / action_dispatch.* / _DISCOURSE_* 等内部字段，HTTP 头以 HTTP_*
    # 出现；我们自己构造的微信请求头则是普通头名。Rack env 只保留 HTTP 头并先把 HTTP_ 转成
    # 常见头名再做凭证过滤，避免 Cookie / User-Api-Key / CSRF 等写进审计表或日志。
    def sanitized_headers(headers)
      return {} if headers.blank?

      entries = headers.to_h
      rack_env =
        entries.keys.any? do |name|
          name = name.to_s
          name.start_with?("HTTP_", "rack.", "action_dispatch.", "_")
        end

      entries.each_with_object({}) do |(name, value), result|
        name = name.to_s
        normalized = name
        if rack_env
          if !name.start_with?("HTTP_") && name != "CONTENT_TYPE" && name != "CONTENT_LENGTH"
            next
          end
          normalized = name.delete_prefix("HTTP_").tr("_", "-")
        end
        next if normalized.match?(SENSITIVE_HEADER)

        result[name] = value.is_a?(Array) ? value.map(&:to_s) : value.to_s
      end
    end

    def request_headers(request)
      sanitized_headers(request.headers)
    end

    def user_agent(request)
      request.user_agent.to_s
    end

    def remote_ip(request)
      request.remote_ip.to_s
    end

    # 只接受普通 JSON 标量 / 数组 / 对象；ActionController::Parameters 转成 Hash。
    def json_value(value)
      case value
      when ActionController::Parameters
        value.to_unsafe_h
      when Hash
        value.each_with_object({}) { |(k, v), h| h[k.to_s] = json_value(v) }
      when Array
        value.map { |v| json_value(v) }
      else
        value
      end
    end

    def parse_json_object(value)
      return {} if value.blank?

      parsed =
        if value.is_a?(String)
          JSON.parse(value)
        else
          json_value(value)
        end
      parsed.is_a?(Hash) ? parsed.deep_stringify_keys : {}
    rescue JSON::ParserError, TypeError
      {}
    end
  end
end
