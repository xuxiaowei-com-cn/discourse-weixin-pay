# frozen_string_literal: true

DiscourseWeixinPay::Engine.routes.draw do
  # Admin API，供后台「微信支付」页面使用。
  get "/summary" => "admin#summary"
  get "/orders" => "admin#orders"
  get "/orders/:out_trade_no" => "admin#order"
  post "/orders/:out_trade_no/query" => "admin#query_order"
  post "/orders/:out_trade_no/close" => "admin#close_order"
  get "/notifications" => "admin#notifications"
  get "/notifications/:id" => "admin#notification"
  get "/refunds" => "admin#refunds"
  post "/refunds" => "admin#create_refund"
  post "/refunds/:id/retry" => "admin#retry_refund"
  post "/refunds/:id/query" => "admin#query_refund"
  get "/client-reports" => "admin#client_reports"
  get "/client-reports/:id" => "admin#client_report"
  get "/api-logs" => "admin#api_logs"
  get "/api-logs/:id" => "admin#api_log"
  get "/products" => "admin#products"
  post "/products" => "admin#create_product"
  get "/groups" => "admin#groups"
  patch "/products/:id" => "admin#update_product"
  post "/grants/:id/retry" => "admin#retry_grant"
end

Discourse::Application.routes.draw do
  # APP 使用的接口（必须登录：默认域名的 User-Api-Key）。
  get "/weixin-pay/products" => "discourse_weixin_pay/app#products"
  get "/weixin-pay/orders" => "discourse_weixin_pay/app#orders"
  post "/weixin-pay/orders" => "discourse_weixin_pay/app#create_order"
  get "/weixin-pay/orders/:out_trade_no" => "discourse_weixin_pay/app#order"
  post "/weixin-pay/orders/:out_trade_no/refresh" => "discourse_weixin_pay/app#refresh_order"
  post "/weixin-pay/orders/:out_trade_no/report" => "discourse_weixin_pay/app#report_order"
  get "/weixin-pay/entitlement" => "discourse_weixin_pay/app#entitlement"

  # 微信支付异步通知：没有登录态 / CSRF，控制器自己验签。
  post "/weixin-pay/notify" => "discourse_weixin_pay/notify#create"

  scope "/admin/plugins/discourse-weixin-pay", constraints: AdminConstraint.new do
    get "/weixin-pay(/*path)" => "discourse_weixin_pay/admin#page"
  end

  mount ::DiscourseWeixinPay::Engine,
        at: "/admin/plugins/discourse-weixin-pay/api"
end
