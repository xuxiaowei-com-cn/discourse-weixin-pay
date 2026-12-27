# frozen_string_literal: true

module ::Jobs
  module DiscourseWeixinPay
    class RetryGrants < ::Jobs::Scheduled
      every 10.minutes

      def execute(_args = nil)
        return if !SiteSetting.weixin_pay_enabled

        ::DiscourseWeixinPay::Grant
          .where(status: %w[pending failed], revoked_at: nil)
          .where.not(group_name: "")
          .order(:id)
          .limit(100)
          .find_each do |grant|
            order = grant.order
            next if order.nil? || !order.paid? || order.fully_refunded?

            ::DiscourseWeixinPay::GrantService.fulfill(order)
          end
      end
    end
  end
end
