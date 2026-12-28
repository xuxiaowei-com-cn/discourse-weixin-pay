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

# == Schema Information
#
# Table name: discourse_weixin_pay_refunds
#
#  id                    :bigint           not null, primary key
#  amount_payer_refund   :integer
#  amount_refund         :integer          not null
#  amount_total          :integer          not null
#  channel               :string(32)
#  currency              :string(16)       default("CNY"), not null
#  error_code            :string(64)
#  error_message         :text
#  funds_account         :string(32)
#  operator_headers      :jsonb
#  operator_ip           :inet             not null
#  operator_user_agent   :text
#  operator_username     :string(60)
#  out_refund_no         :string(64)       not null
#  out_trade_no          :string(32)       not null
#  reason                :string(255)
#  status                :string(16)       default("pending"), not null
#  success_time          :datetime
#  user_received_account :string(64)
#  created_at            :datetime         not null
#  updated_at            :datetime         not null
#  operator_id           :bigint           not null
#  order_id              :bigint           not null
#  transaction_id        :string(32)       not null
#  user_id               :bigint           not null
#  wechat_refund_id      :string(32)
#
# Indexes
#
#  idx_wxpay_refunds_created           (created_at)
#  idx_wxpay_refunds_operator_created  (operator_id,created_at)
#  idx_wxpay_refunds_order_created     (order_id,created_at)
#  idx_wxpay_refunds_out_refund_no     (out_refund_no) UNIQUE
#  idx_wxpay_refunds_status            (status)
#  idx_wxpay_refunds_user_created      (user_id,created_at)
#  idx_wxpay_refunds_wechat_refund_id  (wechat_refund_id) UNIQUE WHERE (wechat_refund_id IS NOT NULL)
#
