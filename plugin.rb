# frozen_string_literal: true

# name: discourse-weixin-pay
# about: 微信支付 APP 支付：下单、查单、异步通知、管理员退款、历史记录与后台可配置的群组发放
# version: 0.1.0
# authors: 徐晓伟
# url: https://cnb.cool/xuxiaowei.com.cn/discourse-weixin-pay
# required_version: 3.2.0

enabled_site_setting :weixin_pay_enabled
register_svg_icon "weixin" if respond_to?(:register_svg_icon)

module ::DiscourseWeixinPay
  PLUGIN_NAME = "discourse-weixin-pay"
end

require_relative "lib/discourse_weixin_pay/engine"

# 这些常量会出现在下面控制器的类体里（rescue_from 等），必须在 Rails 自动加载
# 控制器之前就绪；否则第一次启动会报 uninitialized constant BlockedError。
require_relative "lib/discourse_weixin_pay/errors"
require_relative "lib/discourse_weixin_pay/config"
require_relative "lib/discourse_weixin_pay/signature"
require_relative "lib/discourse_weixin_pay/request_log"
require_relative "lib/discourse_weixin_pay/wechat_api"
require_relative "lib/discourse_weixin_pay/grant_service"
require_relative "lib/discourse_weixin_pay/order_service"
require_relative "lib/discourse_weixin_pay/refund_service"
require_relative "lib/discourse_weixin_pay/notification_service"
require_relative "lib/discourse_weixin_pay/serializers"
require_relative "lib/discourse_weixin_pay/user_message_service"

register_asset "stylesheets/admin/weixin-pay.scss", :admin

add_admin_route "weixin_pay.title", "discourse-weixin-pay", use_new_show_route: true

after_initialize do
  require_relative "app/models/discourse_weixin_pay/product"
  require_relative "app/models/discourse_weixin_pay/order"
  require_relative "app/models/discourse_weixin_pay/notification"
  require_relative "app/models/discourse_weixin_pay/refund"
  require_relative "app/models/discourse_weixin_pay/api_log"
  require_relative "app/models/discourse_weixin_pay/client_report"
  require_relative "app/models/discourse_weixin_pay/grant"

  require_relative "app/controllers/discourse_weixin_pay/app_controller"
  require_relative "app/controllers/discourse_weixin_pay/notify_controller"
  require_relative "app/controllers/discourse_weixin_pay/admin_controller"

  require_relative "app/jobs/scheduled/discourse_weixin_pay/retry_grants"
end
