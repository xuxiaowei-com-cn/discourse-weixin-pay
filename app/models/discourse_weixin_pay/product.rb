# frozen_string_literal: true

module ::DiscourseWeixinPay
  class Product < ::ActiveRecord::Base
    self.table_name = "discourse_weixin_pay_products"

    has_many :orders,
             class_name: "DiscourseWeixinPay::Order",
             foreign_key: :product_id,
             inverse_of: :product
    has_many :grants,
             class_name: "DiscourseWeixinPay::Grant",
             foreign_key: :product_id,
             inverse_of: :product

    scope :ordered_enabled, -> { where(enabled: true).order(:position, :id) }

    before_validation do
      self.currency = currency.to_s.upcase.presence || "CNY"
      self.code = code.to_s.strip
      self.name = name.to_s.strip
      self.description = description.to_s.strip
      self.grant_group_name = grant_group_name.to_s.strip
    end

    validates :code, presence: true, uniqueness: true, length: { maximum: 64 }
    validates :name, presence: true, length: { maximum: 127 }
    validates :description, presence: true, length: { maximum: 127 }
    validates :amount_total, numericality: { only_integer: true, greater_than: 0 }
    validates :currency, presence: true, inclusion: { in: %w[CNY] }
    validates :grant_group_name, length: { maximum: 64 }
    validates :grant_group_name, presence: true, if: :enabled?

    # 商品对应的 Discourse 群组：按名称不区分大小写匹配（APP 也是按组名判断 Honorary-Member）。
    def grant_group
      return if grant_group_name.blank?

      ::Group.where("LOWER(name) = ?", grant_group_name.downcase).first
    end
  end
end

# == Schema Information
#
# Table name: discourse_weixin_pay_products
#
#  id               :bigint           not null, primary key
#  amount_total     :integer          not null
#  code             :string(64)       not null
#  currency         :string(16)       default("CNY"), not null
#  description      :string(127)      not null
#  enabled          :boolean          default(TRUE), not null
#  grant_group_name :string(64)       default(""), not null
#  name             :string(127)      not null
#  position         :integer          default(0), not null
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#
# Indexes
#
#  idx_wxpay_products_code  (code) UNIQUE
#
