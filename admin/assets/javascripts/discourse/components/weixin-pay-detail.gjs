import { on } from "@ember/modifier";
import { eq } from "discourse/truth-helpers";
import { i18n } from "discourse-i18n";

export default <template>
  {{#if @controller.detail}}
    <div class="weixin-pay__detail">
      <div class="weixin-pay__detail-header">
        <h3>{{i18n "weixin_pay.admin.detail"}}</h3>
        <button
          type="button"
          class="btn btn-small btn-default"
          {{on "click" @controller.closeDetail}}
        >
          {{i18n "weixin_pay.admin.close"}}
        </button>
      </div>

      {{#if @controller.isOrders}}
        <div class="weixin-pay__actions">
          <button
            type="button"
            class="btn btn-default"
            {{on "click" @controller.queryOrder}}
          >
            {{i18n "weixin_pay.admin.actions.query_order"}}
          </button>
          {{#unless @controller.detail.paid}}
            <button
              type="button"
              class="btn btn-default"
              {{on "click" @controller.closeOrder}}
            >
              {{i18n "weixin_pay.admin.actions.close_order"}}
            </button>
          {{/unless}}
          {{#if @controller.detail.grant}}
            <button
              type="button"
              class="btn btn-default"
              {{on "click" @controller.retryGrant}}
            >
              {{i18n "weixin_pay.admin.actions.retry_grant"}}
            </button>
          {{/if}}
        </div>

        {{#if @controller.detail.paid}}
          <div class="weixin-pay__refund">
            <h4>{{i18n "weixin_pay.admin.refund_heading"}}</h4>
            <p>
              {{i18n "weixin_pay.admin.refunded_so_far"}}
              {{@controller.detail.refunded_amount_text}}
              /
              {{@controller.detail.amount_text}}
            </p>
            <div class="weixin-pay__field">
              <label>{{i18n "weixin_pay.admin.fields.refund_amount"}}</label>
              <input
                type="number"
                min="0"
                step="0.01"
                value={{@controller.refundAmount}}
                {{on "input" @controller.updateRefundAmount}}
              />
            </div>
            <div class="weixin-pay__field">
              <label>{{i18n "weixin_pay.admin.fields.refund_reason"}}</label>
              <input
                type="text"
                maxlength="80"
                value={{@controller.refundReason}}
                {{on "input" @controller.updateRefundReason}}
              />
            </div>
            <button
              type="button"
              class="btn btn-danger"
              {{on "click" @controller.refundOrder}}
            >
              {{i18n "weixin_pay.admin.actions.refund"}}
            </button>
          </div>
        {{/if}}
      {{/if}}

      {{#if @controller.isRefunds}}
        <div class="weixin-pay__actions">
          <button
            type="button"
            class="btn btn-default"
            {{on "click" @controller.queryRefund}}
          >
            {{i18n "weixin_pay.admin.actions.query_refund"}}
          </button>
          {{#if (eq @controller.detail.status "failed")}}
            <button
              type="button"
              class="btn btn-default"
              {{on "click" @controller.retryRefund}}
            >
              {{i18n "weixin_pay.admin.actions.retry_refund"}}
            </button>
          {{/if}}
        </div>
      {{/if}}

      <details open>
        <summary>{{i18n "weixin_pay.admin.raw_json"}}</summary>
        <pre class="weixin-pay__json">{{@controller.detailJson}}</pre>
      </details>
    </div>
  {{/if}}
</template>
