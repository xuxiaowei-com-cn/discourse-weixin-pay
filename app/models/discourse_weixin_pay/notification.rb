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

# == Schema Information
#
# Table name: discourse_weixin_pay_notifications
#
#  id                       :bigint           not null, primary key
#  appid                    :string(32)
#  decrypted_body           :text
#  decrypted_payload        :jsonb
#  decryption_valid         :boolean
#  event_type               :string(64)
#  header_nonce             :string(64)
#  header_serial            :string(64)
#  header_signature         :text
#  header_timestamp         :string(32)
#  mchid                    :string(32)
#  out_refund_no            :string(64)
#  out_trade_no             :string(32)
#  processed_at             :datetime
#  processing_error         :text
#  processing_status        :string(24)       default("received"), not null
#  raw_body                 :text             not null
#  refund_status            :string(32)
#  remote_ip                :inet
#  request_headers          :jsonb
#  resource_algorithm       :string(32)
#  resource_associated_data :string(64)
#  resource_ciphertext      :text
#  resource_nonce           :string(64)
#  resource_original_type   :string(32)
#  resource_type            :string(32)
#  response_body            :text
#  response_status          :integer
#  signature_valid          :boolean
#  success_time             :datetime
#  summary                  :string(128)
#  trade_state              :string(32)
#  trade_type               :string(16)
#  wechat_created_at        :datetime
#  created_at               :datetime         not null
#  updated_at               :datetime         not null
#  notification_id          :string(64)
#  order_id                 :bigint
#  refund_id                :bigint
#  transaction_id           :string(32)
#  wechat_refund_id         :string(32)
#
# Indexes
#
#  idx_wxpay_notifications_created         (created_at)
#  idx_wxpay_notifications_event_created   (event_type,created_at)
#  idx_wxpay_notifications_notify_id       (notification_id)
#  idx_wxpay_notifications_order           (order_id)
#  idx_wxpay_notifications_out_refund_no   (out_refund_no)
#  idx_wxpay_notifications_out_trade_no    (out_trade_no)
#  idx_wxpay_notifications_refund          (refund_id)
#  idx_wxpay_notifications_transaction_id  (transaction_id)
#
