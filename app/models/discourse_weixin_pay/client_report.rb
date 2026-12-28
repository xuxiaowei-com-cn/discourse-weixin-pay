# frozen_string_literal: true

module ::DiscourseWeixinPay
  class ClientReport < ::ActiveRecord::Base
    self.table_name = "discourse_weixin_pay_client_reports"

    RESULTS = %w[success cancelled failed unknown].freeze

    belongs_to :user
    belongs_to :order, optional: true

    validates :result, inclusion: { in: RESULTS }
  end
end

# == Schema Information
#
# Table name: discourse_weixin_pay_client_reports
#
#  id              :bigint           not null, primary key
#  client_ip       :inet
#  err_code        :integer
#  err_str         :text
#  out_trade_no    :string(32)
#  raw_payload     :jsonb
#  request_headers :jsonb
#  result          :string(16)
#  user_agent      :text
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  order_id        :bigint
#  user_id         :bigint           not null
#
# Indexes
#
#  idx_wxpay_client_reports_created        (created_at)
#  idx_wxpay_client_reports_order_created  (order_id,created_at)
#  idx_wxpay_client_reports_out_trade_no   (out_trade_no)
#  idx_wxpay_client_reports_user_created   (user_id,created_at)
#
