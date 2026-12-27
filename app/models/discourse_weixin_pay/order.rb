# frozen_string_literal: true

module ::DiscourseWeixinPay
  class Order < ::ActiveRecord::Base
    self.table_name = "discourse_weixin_pay_orders"

    STATUSES = %w[created pending paid closed failed].freeze
    REFUND_STATES = %w[none processing partial full].freeze

    belongs_to :user
    belongs_to :product, optional: true
    has_many :refunds,
             class_name: "DiscourseWeixinPay::Refund",
             foreign_key: :order_id,
             inverse_of: :order
    has_many :notifications,
             class_name: "DiscourseWeixinPay::Notification",
             foreign_key: :order_id,
             inverse_of: :order
    has_many :client_reports,
             class_name: "DiscourseWeixinPay::ClientReport",
             foreign_key: :order_id,
             inverse_of: :order
    has_one :grant,
            class_name: "DiscourseWeixinPay::Grant",
            foreign_key: :order_id,
            inverse_of: :order

    validates :status, inclusion: { in: STATUSES }
    validates :refund_state, inclusion: { in: REFUND_STATES }
    validates :out_trade_no, presence: true, uniqueness: true, length: { maximum: 32 }
    validates :amount_total, numericality: { only_integer: true, greater_than: 0 }
    validates :currency, presence: true
    validates :product_code, presence: true
    validates :description, presence: true, length: { maximum: 127 }

    scope :recent_first, -> { order(created_at: :desc, id: :desc) }

    def paid?
      status == "paid"
    end

    def fully_refunded?
      refund_state == "full"
    end

    def rechargeable_refund_remaining
      [amount_total - refunded_amount.to_i, 0].max
    end
  end
end
