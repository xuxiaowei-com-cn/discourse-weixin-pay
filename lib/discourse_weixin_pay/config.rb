# frozen_string_literal: true

module ::DiscourseWeixinPay
  # 站点设置里的商户配置与回调验签材料。
  module Config
    module_function

    API_BASE_URL = "https://api.mch.weixin.qq.com"
    TIMESTAMP_TOLERANCE_SECONDS = 300

    def app_id
      SiteSetting.weixin_pay_app_id.to_s.strip
    end

    def mch_id
      SiteSetting.weixin_pay_mch_id.to_s.strip
    end

    def merchant_serial_no
      SiteSetting.weixin_pay_merchant_serial_no.to_s.strip.upcase
    end

    def merchant_private_key_pem
      normalize_pem(SiteSetting.weixin_pay_merchant_private_key.to_s)
    end

    def merchant_private_key
      pem = merchant_private_key_pem
      raise ConfigurationError, "未配置微信支付商户 API 证书私钥" if pem.blank?

      OpenSSL::PKey.read(pem)
    rescue OpenSSL::PKey::PKeyError => e
      raise ConfigurationError, "微信支付商户 API 证书私钥格式错误：#{e.message}"
    end

    def api_v3_key
      key = SiteSetting.weixin_pay_api_v3_key.to_s
      raise ConfigurationError, "未配置微信支付 APIv3 密钥" if key.blank?
      raise ConfigurationError, "微信支付 APIv3 密钥必须是 32 字节" if key.bytesize != 32

      key
    end

    def wechatpay_public_key_id
      SiteSetting.weixin_pay_wechatpay_public_key_id.to_s.strip
    end

    def wechatpay_public_key_pem
      normalize_pem(SiteSetting.weixin_pay_wechatpay_public_key.to_s)
    end

    def platform_certificate_pems
      text = normalize_pem(SiteSetting.weixin_pay_wechatpay_platform_certificates.to_s)
      text.scan(/-----BEGIN CERTIFICATE-----.*?-----END CERTIFICATE-----/m)
    end

    def notify_url
      configured = SiteSetting.weixin_pay_notify_base_url.to_s.strip
      base = configured.presence || Discourse.base_url
      "#{base.chomp("/")}/weixin-pay/notify"
    end

    def order_expire_seconds
      minutes = SiteSetting.weixin_pay_order_expire_minutes.to_i
      minutes = 30 if minutes <= 0
      minutes.clamp(5, 900) * 60
    end

    # 一条通知可能用微信支付公钥，也可能用平台证书签名；按 Wechatpay-Serial 选。
    def verification_public_key(serial)
      value = serial.to_s.strip
      return if value.blank?

      if wechatpay_public_key_id.present? && value == wechatpay_public_key_id
        pem = wechatpay_public_key_pem
        raise ConfigurationError, "已配置微信支付公钥 ID，但未填写微信支付公钥" if pem.blank?

        return OpenSSL::PKey.read(pem)
      end

      platform_certificate_pems.each do |certificate_pem|
        cert = OpenSSL::X509::Certificate.new(certificate_pem)
        return cert.public_key if cert.serial.to_s(16).upcase == value.upcase
      end

      nil
    rescue OpenSSL::PKey::PKeyError, OpenSSL::X509::CertificateError => e
      raise ConfigurationError, "微信支付验签公钥/平台证书格式错误：#{e.message}"
    end

    def missing_settings
      missing = []
      missing << "weixin_pay_app_id" if app_id.blank?
      missing << "weixin_pay_mch_id" if mch_id.blank?
      missing << "weixin_pay_merchant_serial_no" if merchant_serial_no.blank?
      missing << "weixin_pay_merchant_private_key" if merchant_private_key_pem.blank?
      missing << "weixin_pay_api_v3_key" if SiteSetting.weixin_pay_api_v3_key.to_s.blank?

      has_public_key =
        wechatpay_public_key_id.present? && wechatpay_public_key_pem.present?
      has_platform_certificates = platform_certificate_pems.present?
      if !has_public_key && !has_platform_certificates
        missing << "weixin_pay_wechatpay_public_key"
      end

      missing
    end

    def assert_configured!
      missing = missing_settings
      return if missing.empty?

      raise ConfigurationError, "微信支付配置不完整：#{missing.join(", ")}"
    end

    # 站点设置里的私钥 / 公钥可能粘贴成带字面 \n 的一行，也允许真正的多行 PEM。
    def normalize_pem(value)
      value.to_s.gsub("\\n", "\n").strip
    end
  end
end
