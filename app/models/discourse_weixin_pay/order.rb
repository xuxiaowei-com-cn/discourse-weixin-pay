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

# == Schema Information
#
# Table name: discourse_weixin_pay_orders
#
#  id                 :bigint           not null, primary key
#  amount_payer_total :integer
#  amount_total       :integer          not null
#  appid              :string(32)
#  attach             :string(128)
#  bank_type          :string(32)
#  client_channel     :string(32)
#  client_environment :jsonb            not null
#  client_ip          :inet             not null
#  client_platform    :string(16)
#  closed_at          :datetime
#  currency           :string(16)       default("CNY"), not null
#  description        :string(127)      not null
#  mchid              :string(32)
#  notified_at        :datetime
#  out_trade_no       :string(32)       not null
#  paid_at            :datetime
#  payer_openid       :string(128)
#  product_code       :string(64)       not null
#  refund_state       :string(16)       default("none"), not null
#  refunded_amount    :integer          default(0), not null
#  request_body       :jsonb
#  request_headers    :jsonb
#  status             :string(24)       default("created"), not null
#  time_expire        :datetime
#  trade_state        :string(32)
#  trade_state_desc   :string(256)
#  user_agent         :text
#  username           :string(60)
#  created_at         :datetime         not null
#  updated_at         :datetime         not null
#  prepay_id          :string(64)
#  product_id         :bigint           not null
#  transaction_id     :string(32)
#  user_id            :bigint           not null
#
# Indexes
#
#  idx_wxpay_orders_created              (created_at)
#  idx_wxpay_orders_out_trade_no         (out_trade_no) UNIQUE
#  idx_wxpay_orders_product              (product_id)
#  idx_wxpay_orders_status_created       (status,created_at)
#  idx_wxpay_orders_transaction_id       (transaction_id) UNIQUE WHERE (transaction_id IS NOT NULL)
#  idx_wxpay_orders_user_created         (user_id,created_at)
#  idx_wxpay_orders_user_product_status  (user_id,product_id,status)
#
