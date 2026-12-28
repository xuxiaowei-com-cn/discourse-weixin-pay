# frozen_string_literal: true

module ::DiscourseWeixinPay
  class Grant < ::ActiveRecord::Base
    self.table_name = "discourse_weixin_pay_grants"

    STATUSES = %w[pending active failed revoked].freeze

    belongs_to :user
    belongs_to :order
    belongs_to :product, optional: true
    belongs_to :revoked_by_refund,
               class_name: "DiscourseWeixinPay::Refund",
               foreign_key: :revoked_by_refund_id,
               optional: true

    validates :status, inclusion: { in: STATUSES }
    validates :group_name, length: { maximum: 64 }

    scope :active, -> { where(status: "active", revoked_at: nil) }

    def active?
      status == "active" && revoked_at.nil?
    end
  end
end

# == Schema Information
#
# Table name: discourse_weixin_pay_grants
#
#  id                      :bigint           not null, primary key
#  attempts                :integer          default(0), not null
#  expires_at              :datetime
#  granted_at              :datetime
#  group_added_at          :datetime
#  group_name              :string(64)       not null
#  last_error              :text
#  product_code            :string(64)       not null
#  revoke_reason           :string(64)
#  revoked_at              :datetime
#  status                  :string(16)       default("pending"), not null
#  was_group_member_before :boolean          default(FALSE), not null
#  created_at              :datetime         not null
#  updated_at              :datetime         not null
#  order_id                :bigint           not null
#  product_id              :bigint           not null
#  revoked_by_refund_id    :bigint
#  user_id                 :bigint           not null
#
# Indexes
#
#  idx_wxpay_grants_order_id              (order_id) UNIQUE
#  idx_wxpay_grants_revoked_by_refund     (revoked_by_refund_id)
#  idx_wxpay_grants_status                (status)
#  idx_wxpay_grants_user_product_revoked  (user_id,product_code,revoked_at)
#
