# frozen_string_literal: true

module ::DiscourseWeixinPay
  class Refund < ::ActiveRecord::Base
    self.table_name = "discourse_weixin_pay_refunds"

    STATUSES = %w[pending processing success abnormal closed failed].freeze

    belongs_to :order
    belongs_to :user
    belongs_to :operator, class_name: "::User"
    has_many :notifications,
             class_name: "DiscourseWeixinPay::Notification",
             foreign_key: :refund_id,
             inverse_of: :refund

    validates :status, inclusion: { in: STATUSES }
    validates :out_refund_no, presence: true, uniqueness: true, length: { maximum: 64 }
    validates :amount_refund, numericality: { only_integer: true, greater_than: 0 }
    validates :amount_total, numericality: { only_integer: true, greater_than: 0 }

    scope :recent_first, -> { order(created_at: :desc, id: :desc) }

    def success?
      status == "success"
    end

    def in_flight?
      %w[pending processing].include?(status)
    end
  end
end
