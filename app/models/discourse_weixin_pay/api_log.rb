# frozen_string_literal: true

module ::DiscourseWeixinPay
  class ApiLog < ::ActiveRecord::Base
    self.table_name = "discourse_weixin_pay_api_logs"

    belongs_to :order, optional: true
    belongs_to :refund, optional: true
    belongs_to :actor_user, class_name: "::User", optional: true
  end
end
