# frozen_string_literal: true

module ::DiscourseWeixinPay
  # 支付成功后的权益发放：把用户加入后台为商品配置的 Discourse 群组。
  #
  # grants 是发放/撤销流水：记录是不是本来就已在群里（退款时据此决定要不要移出）、
  # 是否已成功加群、失败原因与重试次数。APP 的 Pro 权益仍由现有的群组成员逻辑判断。
  module GrantService
    module_function

    def fulfill(order)
      grant = Grant.find_or_initialize_by(order_id: order.id)
      group_name = grant.group_name.to_s
      if group_name.blank?
        group_name = order.product&.grant_group_name.to_s
      end
      if group_name.blank?
        return grant if grant.persisted?

        # 后台还没为这个商品配置发放群组：保留一条 pending 流水，方便管理员在后台看到。
        grant.assign_attributes(
          user_id: order.user_id,
          product_id: order.product_id,
          product_code: order.product_code,
          group_name: "",
          status: "pending",
          granted_at: Time.zone.now,
          last_error: "商品未配置发放群组",
        )
        grant.save!
        return grant
      end
      group = find_group(group_name)

      if grant.new_record?
        grant.assign_attributes(
          user_id: order.user_id,
          product_id: order.product_id,
          product_code: order.product_code,
          group_name: group_name,
          status: "pending",
          granted_at: Time.zone.now,
          was_group_member_before:
            group.present? ? member?(group, order.user_id) : false,
        )
        grant.save!
      elsif grant.group_name.blank?
        # 之前因为商品还没配置群组而留下了 pending 流水；现在群组配置好了，补上并重新发放。
        grant.assign_attributes(
          group_name: group_name,
          was_group_member_before:
            group.present? ? member?(group, order.user_id) : false,
          last_error: nil,
        )
        grant.save!
      end

      return grant if grant.revoked_at.present? || grant.status == "revoked"
      return grant if grant.active?
      return grant if group.nil?

      message_kind = nil
      grant.with_lock do
        next if grant.revoked_at.present? || grant.status == "revoked"
        next if grant.active?
        next if group.nil?

        regrant = grant.attempts.to_i.positive?
        begin
          grant.attempts += 1
          if member?(group, order.user_id)
            mark_active!(grant)
          else
            ::GroupManager.new(group).add([order.user_id], automatic: true)
            if member?(group, order.user_id)
              mark_active!(grant)
            else
              mark_failed!(grant, "加入群组 #{group.name} 后查不到成员关系")
            end
          end
        rescue StandardError => e
          mark_failed!(grant, "#{e.class}: #{e.message}")
        end

        if grant.active?
          message_kind = regrant ? :regrant : :grant
        end
      end

      if message_kind
        UserMessageService.grant_succeeded(grant, regrant: message_kind == :regrant)
      end

      grant
    rescue StandardError => e
      Rails.logger.error("[discourse-weixin-pay] 发放权益失败 order=#{order.id}: #{e.class}: #{e.message}")
      grant
    end

    # 全额退款成功时调用。下单前已经在群里的用户不移出（不是这笔付款带来的成员关系）。
    def revoke_for_full_refund(refund)
      order = refund.order
      grant = Grant.find_by(order_id: order.id)
      return nil if grant.nil?
      return grant if grant.revoked_at.present?

      now = Time.zone.now

      begin
        if !grant.was_group_member_before
          group = find_group(grant.group_name)
          if group.present?
            ::GroupManager.new(group).remove([grant.user_id])
          end
        end
      rescue StandardError => e
        grant.update!(
          last_error: "退款后移出群组失败：#{e.class}: #{e.message}".truncate(2000),
        )
        return grant
      end

      grant.update!(
        status: "revoked",
        revoked_at: now,
        revoke_reason: "refund",
        revoked_by_refund_id: refund.id,
        last_error: nil,
      )
      grant
    end

    def active_grant_for(user_id:, product_id:)
      Grant
        .where(user_id: user_id, product_id: product_id, status: "active", revoked_at: nil)
        .order(id: :desc)
        .first
    end

    # 后台「重试」：已全额退款的走撤销，否则重新发放（已 active 时是无害的）。
    def retry!(grant)
      order = grant.order
      if order.fully_refunded?
        refund = order.refunds.where(status: "success").order(id: :desc).first
        if refund
          grant.update!(status: "active") if grant.status == "failed" && grant.revoked_at.nil?
          revoke_for_full_refund(refund)
        end
      else
        grant.update!(status: "pending") if grant.status == "failed"
        grant.update!(revoked_at: nil, revoke_reason: nil, revoked_by_refund_id: nil) if grant.revoked_at.present? && !order.fully_refunded?
        fulfill(order)
      end
      grant.reload
    end

    def mark_active!(grant)
      now = Time.zone.now
      grant.update!(
        status: "active",
        group_added_at: grant.group_added_at || now,
        last_error: nil,
      )
      grant
    end

    def mark_failed!(grant, message)
      grant.update!(status: "failed", last_error: message.to_s.truncate(2000))
      grant
    end

    def member?(group, user_id)
      ::GroupUser.exists?(group_id: group.id, user_id: user_id)
    end

    def find_group(name)
      return nil if name.blank?

      ::Group.where("LOWER(name) = ?", name.to_s.downcase).first
    end
  end
end
