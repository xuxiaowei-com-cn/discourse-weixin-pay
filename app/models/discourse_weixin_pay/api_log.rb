# frozen_string_literal: true

module ::DiscourseWeixinPay
  class ApiLog < ::ActiveRecord::Base
    self.table_name = "discourse_weixin_pay_api_logs"

    belongs_to :order, optional: true
    belongs_to :refund, optional: true
    belongs_to :actor_user, class_name: "::User", optional: true
  end
end

# == Schema Information
#
# Table name: discourse_weixin_pay_api_logs
#
#  id                :bigint           not null, primary key
#  action            :string(32)       not null
#  actor_ip          :inet
#  duration_ms       :integer
#  error_code        :string(64)
#  error_message     :text
#  http_method       :string(8)
#  request_body      :text
#  request_headers   :jsonb
#  request_url       :text
#  response_body     :text
#  response_headers  :jsonb
#  response_status   :integer
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  actor_user_id     :bigint
#  order_id          :bigint
#  refund_id         :bigint
#  wechat_request_id :string(64)
#
# Indexes
#
#  idx_wxpay_api_logs_action_created  (action,created_at)
#  idx_wxpay_api_logs_created         (created_at)
#  idx_wxpay_api_logs_order           (order_id)
#  idx_wxpay_api_logs_refund          (refund_id)
#
