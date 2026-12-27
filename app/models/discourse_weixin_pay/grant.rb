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
