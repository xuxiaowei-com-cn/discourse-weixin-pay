# frozen_string_literal: true

class CreateDiscourseWeixinPayTables < ActiveRecord::Migration[8.0]
  def up
    create_table :discourse_weixin_pay_products do |t|
      t.string :code, limit: 64, null: false
      t.string :name, limit: 127, null: false
      t.string :description, limit: 127, null: false
      t.integer :amount_total, null: false
      t.string :currency, limit: 16, null: false, default: "CNY"
      t.string :grant_group_name, limit: 64, null: false, default: ""
      t.boolean :enabled, null: false, default: true
      t.integer :position, null: false, default: 0
      t.timestamps
    end
    add_index :discourse_weixin_pay_products, :code, unique: true, name: "idx_wxpay_products_code"
    add_check_constraint :discourse_weixin_pay_products,
                         "amount_total > 0",
                         name: "wxpay_products_amount_positive"

    create_table :discourse_weixin_pay_orders do |t|
      t.bigint :user_id, null: false
      t.string :username, limit: 60
      t.string :appid, limit: 32
      t.string :mchid, limit: 32
      t.bigint :product_id, null: false
      t.string :product_code, limit: 64, null: false
      t.string :out_trade_no, limit: 32, null: false
      t.string :description, limit: 127, null: false
      t.integer :amount_total, null: false
      t.string :currency, limit: 16, null: false, default: "CNY"
      t.string :status, limit: 24, null: false, default: "created"
      t.string :trade_state, limit: 32
      t.string :trade_state_desc, limit: 256
      t.string :transaction_id, limit: 32
      t.string :prepay_id, limit: 64
      t.datetime :time_expire
      t.datetime :paid_at
      t.datetime :notified_at
      t.datetime :closed_at
      t.string :payer_openid, limit: 128
      t.string :bank_type, limit: 32
      t.integer :amount_payer_total
      t.integer :refunded_amount, null: false, default: 0
      t.string :refund_state, limit: 16, null: false, default: "none"
      t.string :attach, limit: 128
      t.inet :client_ip, null: false
      t.text :user_agent
      t.jsonb :request_headers
      t.jsonb :request_body
      t.string :client_platform, limit: 16
      t.string :client_channel, limit: 32
      t.jsonb :client_environment, null: false, default: {}
      t.timestamps
    end
    add_index :discourse_weixin_pay_orders, :out_trade_no, unique: true,
              name: "idx_wxpay_orders_out_trade_no"
    add_index :discourse_weixin_pay_orders, :transaction_id, unique: true,
              where: "transaction_id IS NOT NULL",
              name: "idx_wxpay_orders_transaction_id"
    add_index :discourse_weixin_pay_orders, %i[user_id created_at],
              name: "idx_wxpay_orders_user_created"
    add_index :discourse_weixin_pay_orders, %i[status created_at],
              name: "idx_wxpay_orders_status_created"
    add_index :discourse_weixin_pay_orders, %i[user_id product_id status],
              name: "idx_wxpay_orders_user_product_status"
    add_index :discourse_weixin_pay_orders, :product_id, name: "idx_wxpay_orders_product"
    add_index :discourse_weixin_pay_orders, :created_at, name: "idx_wxpay_orders_created"

    create_table :discourse_weixin_pay_notifications do |t|
      t.string :notification_id, limit: 64
      t.string :event_type, limit: 64
      t.string :summary, limit: 128
      t.datetime :wechat_created_at
      t.string :resource_type, limit: 32
      t.string :resource_original_type, limit: 32
      t.string :resource_algorithm, limit: 32
      t.string :appid, limit: 32
      t.string :mchid, limit: 32
      t.bigint :order_id
      t.bigint :refund_id
      t.string :out_trade_no, limit: 32
      t.string :transaction_id, limit: 32
      t.string :out_refund_no, limit: 64
      t.string :wechat_refund_id, limit: 32
      t.string :trade_type, limit: 16
      t.string :trade_state, limit: 32
      t.string :refund_status, limit: 32
      t.datetime :success_time
      t.string :header_timestamp, limit: 32
      t.string :header_nonce, limit: 64
      t.string :header_serial, limit: 64
      t.text :header_signature
      t.text :raw_body, null: false
      t.text :resource_ciphertext
      t.string :resource_nonce, limit: 64
      t.string :resource_associated_data, limit: 64
      t.text :decrypted_body
      t.jsonb :decrypted_payload
      t.boolean :signature_valid
      t.boolean :decryption_valid
      t.string :processing_status, limit: 24, null: false, default: "received"
      t.text :processing_error
      t.integer :response_status
      t.text :response_body
      t.inet :remote_ip
      t.jsonb :request_headers
      t.datetime :processed_at
      t.timestamps
    end
    add_index :discourse_weixin_pay_notifications, :notification_id,
              name: "idx_wxpay_notifications_notify_id"
    add_index :discourse_weixin_pay_notifications, %i[event_type created_at],
              name: "idx_wxpay_notifications_event_created"
    add_index :discourse_weixin_pay_notifications, :order_id, name: "idx_wxpay_notifications_order"
    add_index :discourse_weixin_pay_notifications, :refund_id, name: "idx_wxpay_notifications_refund"
    add_index :discourse_weixin_pay_notifications, :out_trade_no,
              name: "idx_wxpay_notifications_out_trade_no"
    add_index :discourse_weixin_pay_notifications, :out_refund_no,
              name: "idx_wxpay_notifications_out_refund_no"
    add_index :discourse_weixin_pay_notifications, :transaction_id,
              name: "idx_wxpay_notifications_transaction_id"
    add_index :discourse_weixin_pay_notifications, :created_at,
              name: "idx_wxpay_notifications_created"

    create_table :discourse_weixin_pay_refunds do |t|
      t.bigint :order_id, null: false
      t.bigint :user_id, null: false
      t.bigint :operator_id, null: false
      t.string :operator_username, limit: 60
      t.string :out_refund_no, limit: 64, null: false
      t.string :out_trade_no, limit: 32, null: false
      t.string :transaction_id, limit: 32, null: false
      t.string :wechat_refund_id, limit: 32
      t.string :status, limit: 16, null: false, default: "pending"
      t.integer :amount_refund, null: false
      t.integer :amount_total, null: false
      t.integer :amount_payer_refund
      t.string :currency, limit: 16, null: false, default: "CNY"
      t.string :reason, limit: 255
      t.string :funds_account, limit: 32
      t.string :channel, limit: 32
      t.string :user_received_account, limit: 64
      t.datetime :success_time
      t.string :error_code, limit: 64
      t.text :error_message
      t.inet :operator_ip, null: false
      t.text :operator_user_agent
      t.jsonb :operator_headers
      t.timestamps
    end
    add_index :discourse_weixin_pay_refunds, :out_refund_no, unique: true,
              name: "idx_wxpay_refunds_out_refund_no"
    add_index :discourse_weixin_pay_refunds, :wechat_refund_id, unique: true,
              where: "wechat_refund_id IS NOT NULL",
              name: "idx_wxpay_refunds_wechat_refund_id"
    add_index :discourse_weixin_pay_refunds, %i[order_id created_at],
              name: "idx_wxpay_refunds_order_created"
    add_index :discourse_weixin_pay_refunds, %i[user_id created_at],
              name: "idx_wxpay_refunds_user_created"
    add_index :discourse_weixin_pay_refunds, %i[operator_id created_at],
              name: "idx_wxpay_refunds_operator_created"
    add_index :discourse_weixin_pay_refunds, :status, name: "idx_wxpay_refunds_status"
    add_index :discourse_weixin_pay_refunds, :created_at, name: "idx_wxpay_refunds_created"

    create_table :discourse_weixin_pay_api_logs do |t|
      t.string :action, limit: 32, null: false
      t.string :http_method, limit: 8
      t.text :request_url
      t.jsonb :request_headers
      t.text :request_body
      t.integer :response_status
      t.jsonb :response_headers
      t.text :response_body
      t.string :wechat_request_id, limit: 64
      t.string :error_code, limit: 64
      t.text :error_message
      t.integer :duration_ms
      t.bigint :order_id
      t.bigint :refund_id
      t.bigint :actor_user_id
      t.inet :actor_ip
      t.timestamps
    end
    add_index :discourse_weixin_pay_api_logs, %i[action created_at],
              name: "idx_wxpay_api_logs_action_created"
    add_index :discourse_weixin_pay_api_logs, :order_id, name: "idx_wxpay_api_logs_order"
    add_index :discourse_weixin_pay_api_logs, :refund_id, name: "idx_wxpay_api_logs_refund"
    add_index :discourse_weixin_pay_api_logs, :created_at, name: "idx_wxpay_api_logs_created"

    create_table :discourse_weixin_pay_client_reports do |t|
      t.bigint :user_id, null: false
      t.bigint :order_id
      t.string :out_trade_no, limit: 32
      t.string :result, limit: 16
      t.integer :err_code
      t.text :err_str
      t.jsonb :raw_payload
      t.inet :client_ip
      t.text :user_agent
      t.jsonb :request_headers
      t.timestamps
    end
    add_index :discourse_weixin_pay_client_reports, %i[user_id created_at],
              name: "idx_wxpay_client_reports_user_created"
    add_index :discourse_weixin_pay_client_reports, %i[order_id created_at],
              name: "idx_wxpay_client_reports_order_created"
    add_index :discourse_weixin_pay_client_reports, :out_trade_no,
              name: "idx_wxpay_client_reports_out_trade_no"
    add_index :discourse_weixin_pay_client_reports, :created_at,
              name: "idx_wxpay_client_reports_created"

    create_table :discourse_weixin_pay_grants do |t|
      t.bigint :user_id, null: false
      t.bigint :order_id, null: false
      t.bigint :product_id, null: false
      t.string :product_code, limit: 64, null: false
      t.string :group_name, limit: 64, null: false
      t.string :status, limit: 16, null: false, default: "pending"
      t.boolean :was_group_member_before, null: false, default: false
      t.datetime :granted_at
      t.datetime :group_added_at
      t.datetime :expires_at
      t.integer :attempts, null: false, default: 0
      t.text :last_error
      t.datetime :revoked_at
      t.string :revoke_reason, limit: 64
      t.bigint :revoked_by_refund_id
      t.timestamps
    end
    add_index :discourse_weixin_pay_grants, :order_id, unique: true,
              name: "idx_wxpay_grants_order_id"
    add_index :discourse_weixin_pay_grants, %i[user_id product_code revoked_at],
              name: "idx_wxpay_grants_user_product_revoked"
    add_index :discourse_weixin_pay_grants, :status, name: "idx_wxpay_grants_status"
    add_index :discourse_weixin_pay_grants, :revoked_by_refund_id,
              name: "idx_wxpay_grants_revoked_by_refund"

    # 初始商品：Pro 买断，¥48.00（4800 分）。发放群组由后台选择后再启用商品，
    # 代码里不写死群组名（Honorary-Member 不是常量）。
    execute <<~SQL
      INSERT INTO discourse_weixin_pay_products
        (code, name, description, amount_total, currency, grant_group_name, enabled, position, created_at, updated_at)
      VALUES
        ('io.xuxiaowei.www.lifetime', '论坛坞 Pro', '论坛坞 Pro 永久解锁', 4800, 'CNY', '', FALSE, 0, NOW(), NOW())
      ON CONFLICT (code) DO NOTHING
    SQL
  end

  def down
    drop_table :discourse_weixin_pay_grants
    drop_table :discourse_weixin_pay_client_reports
    drop_table :discourse_weixin_pay_api_logs
    drop_table :discourse_weixin_pay_refunds
    drop_table :discourse_weixin_pay_notifications
    drop_table :discourse_weixin_pay_orders
    drop_table :discourse_weixin_pay_products
  end
end
