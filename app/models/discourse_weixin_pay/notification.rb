# frozen_string_literal: true

module ::DiscourseWeixinPay
  class Notification < ::ActiveRecord::Base
    self.table_name = "discourse_weixin_pay_notifications"

    PROCESSING_STATUSES = %w[received processed duplicate ignored failed].freeze

    belongs_to :order, optional: true
    belongs_to :refund, optional: true

    validates :processing_status, inclusion: { in: PROCESSING_STATUSES }
  end
end
