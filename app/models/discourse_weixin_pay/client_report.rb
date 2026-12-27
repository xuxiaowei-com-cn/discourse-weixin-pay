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
