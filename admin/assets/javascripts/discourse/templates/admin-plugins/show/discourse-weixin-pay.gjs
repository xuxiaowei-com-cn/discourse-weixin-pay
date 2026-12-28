import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import DPageSubheader from "discourse/ui-kit/d-page-subheader";
import dFormatDate from "discourse/ui-kit/helpers/d-format-date";
import { eq } from "discourse/truth-helpers";
import { i18n } from "discourse-i18n";

export default <template>
  <section class="admin-detail weixin-pay">
    <DPageSubheader
      @titleLabel={{i18n "weixin_pay.admin.title"}}
      @descriptionLabel={{i18n "weixin_pay.admin.description"}}
    >
      <:actions as |actions|>
        <actions.Default
          @action={{@controller.refreshAll}}
          @icon="arrows-rotate"
          @label="weixin_pay.admin.refresh_all"
        />
      </:actions>
    </DPageSubheader>

    <p class="weixin-pay__settings-link">
      <a href="/admin/plugins/discourse-weixin-pay/settings">
        {{i18n "weixin_pay.admin.open_settings"}}
      </a>
    </p>

    {{#if @controller.summary.missing_settings.length}}
      <div class="alert alert-warning weixin-pay__warning">
        <strong>{{i18n "weixin_pay.admin.missing_settings"}}</strong>
        {{#each @controller.summary.missing_settings as |name|}}
          <code>{{name}}</code>
        {{/each}}
      </div>
    {{/if}}

    <div class="weixin-pay__stats">
      <span>
        {{i18n "weixin_pay.admin.stats.orders"}}
        <strong>{{@controller.summary.counts.orders}}</strong>
      </span>
      <span>
        {{i18n "weixin_pay.admin.stats.paid_orders"}}
        <strong>{{@controller.summary.counts.paid_orders}}</strong>
      </span>
      <span>
        {{i18n "weixin_pay.admin.stats.notifications"}}
        <strong>{{@controller.summary.counts.notifications}}</strong>
      </span>
      <span>
        {{i18n "weixin_pay.admin.stats.refunds"}}
        <strong>{{@controller.summary.counts.refunds}}</strong>
      </span>
      <span>
        {{i18n "weixin_pay.admin.stats.client_reports"}}
        <strong>{{@controller.summary.counts.client_reports}}</strong>
      </span>
      <span>
        {{i18n "weixin_pay.admin.stats.api_logs"}}
        <strong>{{@controller.summary.counts.api_logs}}</strong>
      </span>
      <span>
        {{i18n "weixin_pay.admin.stats.failed_grants"}}
        <strong>{{@controller.summary.counts.failed_grants}}</strong>
      </span>
    </div>

    <nav class="weixin-pay__tabs">
      {{#each @controller.tabs as |tab|}}
        <button
          type="button"
          class="btn btn-default weixin-pay__tab {{tab.cssClass}}"
          {{on "click" (fn @controller.selectTab tab.id)}}
        >
          {{tab.label}}
        </button>
      {{/each}}
    </nav>

    {{#if @controller.message}}
      <div class="alert alert-info weixin-pay__message">{{@controller.message}}</div>
    {{/if}}

    {{#unless @controller.isProducts}}
      <div class="weixin-pay__toolbar">
        <input
          type="search"
          class="weixin-pay__search"
          value={{@controller.query}}
          placeholder={{i18n "weixin_pay.admin.search_placeholder"}}
          {{on "input" @controller.updateQuery}}
        />
        <button
          type="button"
          class="btn btn-primary"
          {{on "click" @controller.search}}
        >
          {{i18n "weixin_pay.admin.search"}}
        </button>
        <span class="weixin-pay__pagination">
          <button
            type="button"
            class="btn btn-default btn-small"
            disabled={{eq @controller.page 1}}
            {{on "click" @controller.previousPage}}
          >
            {{i18n "weixin_pay.admin.previous_page"}}
          </button>
          <span>
            {{i18n
              "weixin_pay.admin.page_info"
              page=@controller.page
              pages=@controller.totalPages
              total=@controller.total
            }}
          </span>
          <button
            type="button"
            class="btn btn-default btn-small"
            disabled={{eq @controller.page @controller.totalPages}}
            {{on "click" @controller.nextPage}}
          >
            {{i18n "weixin_pay.admin.next_page"}}
          </button>
        </span>
      </div>

      {{#if @controller.loading}}
        <p class="weixin-pay__empty">{{i18n "weixin_pay.admin.loading"}}</p>
      {{/if}}

      {{#if @controller.isOrders}}
        {{#if @controller.rows.length}}
          <table class="d-table weixin-pay__table">
            <thead>
              <tr>
                <th>{{i18n "weixin_pay.admin.columns.created_at"}}</th>
                <th>{{i18n "weixin_pay.admin.columns.out_trade_no"}}</th>
                <th>{{i18n "weixin_pay.admin.columns.user"}}</th>
                <th>{{i18n "weixin_pay.admin.columns.amount"}}</th>
                <th>{{i18n "weixin_pay.admin.columns.status"}}</th>
                <th>{{i18n "weixin_pay.admin.columns.refund"}}</th>
                <th>{{i18n "weixin_pay.admin.columns.paid_at"}}</th>
                <th></th>
              </tr>
            </thead>
            <tbody>
              {{#each @controller.rows as |order|}}
                <tr>
                  <td>{{dFormatDate order.created_at}}</td>
                  <td><code>{{order.out_trade_no}}</code></td>
                  <td>
                    {{#if order.username}}
                      <a href="/u/{{order.username}}">{{order.username}}</a>
                    {{else}}
                      -
                    {{/if}}
                  </td>
                  <td>{{order.amount_text}}</td>
                  <td>
                    {{#if (eq order.status "created")}}
                      <span
                        class="weixin-pay__status weixin-pay__status--info"
                      >{{i18n "weixin_pay.admin.order_statuses.created"}}</span>
                    {{else if (eq order.status "pending")}}
                      <span
                        class="weixin-pay__status weixin-pay__status--warning"
                      >{{i18n "weixin_pay.admin.order_statuses.pending"}}</span>
                    {{else if (eq order.status "paid")}}
                      <span
                        class="weixin-pay__status weixin-pay__status--success"
                      >{{i18n "weixin_pay.admin.order_statuses.paid"}}</span>
                    {{else if (eq order.status "closed")}}
                      <span
                        class="weixin-pay__status weixin-pay__status--neutral"
                      >{{i18n "weixin_pay.admin.order_statuses.closed"}}</span>
                    {{else if (eq order.status "failed")}}
                      <span
                        class="weixin-pay__status weixin-pay__status--danger"
                      >{{i18n "weixin_pay.admin.order_statuses.failed"}}</span>
                    {{else}}
                      <span
                        class="weixin-pay__status weixin-pay__status--neutral"
                      >{{i18n "weixin_pay.admin.order_statuses.unknown"}}</span>
                    {{/if}}
                  </td>
                  <td>
                    {{#if (eq order.refund_state "none")}}
                      <span
                        class="weixin-pay__status weixin-pay__status--neutral"
                      >{{i18n "weixin_pay.admin.refund_states.none"}}</span>
                    {{else if (eq order.refund_state "processing")}}
                      <span
                        class="weixin-pay__status weixin-pay__status--info"
                      >{{i18n "weixin_pay.admin.refund_states.processing"}}</span>
                    {{else if (eq order.refund_state "partial")}}
                      <span
                        class="weixin-pay__status weixin-pay__status--warning"
                      >{{i18n "weixin_pay.admin.refund_states.partial"}}</span>
                    {{else if (eq order.refund_state "full")}}
                      <span
                        class="weixin-pay__status weixin-pay__status--danger"
                      >{{i18n "weixin_pay.admin.refund_states.full"}}</span>
                    {{else}}
                      <span
                        class="weixin-pay__status weixin-pay__status--neutral"
                      >{{i18n "weixin_pay.admin.refund_states.unknown"}}</span>
                    {{/if}}
                  </td>
                  <td>
                    {{#if order.paid_at}}
                      {{dFormatDate order.paid_at}}
                    {{else}}
                      -
                    {{/if}}
                  </td>
                  <td>
                    <button
                      type="button"
                      class="btn btn-small"
                      {{on "click" (fn @controller.openRow order)}}
                    >
                      {{i18n "weixin_pay.admin.detail"}}
                    </button>
                  </td>
                </tr>
              {{/each}}
            </tbody>
          </table>
        {{else}}
          <p class="weixin-pay__empty">{{i18n "weixin_pay.admin.no_rows"}}</p>
        {{/if}}
      {{/if}}

      {{#if @controller.isNotifications}}
        {{#if @controller.rows.length}}
          <table class="d-table weixin-pay__table">
            <thead>
              <tr>
                <th>{{i18n "weixin_pay.admin.columns.created_at"}}</th>
                <th>{{i18n "weixin_pay.admin.columns.event_type"}}</th>
                <th>{{i18n "weixin_pay.admin.columns.out_trade_no"}}</th>
                <th>{{i18n "weixin_pay.admin.columns.out_refund_no"}}</th>
                <th>{{i18n "weixin_pay.admin.columns.processing_status"}}</th>
                <th>{{i18n "weixin_pay.admin.columns.signature_valid"}}</th>
                <th></th>
              </tr>
            </thead>
            <tbody>
              {{#each @controller.rows as |row|}}
                <tr>
                  <td>{{dFormatDate row.created_at}}</td>
                  <td>{{row.event_type}}</td>
                  <td>{{row.out_trade_no}}</td>
                  <td>{{row.out_refund_no}}</td>
                  <td>{{row.processing_status}}</td>
                  <td>{{row.signature_valid}}</td>
                  <td>
                    <button
                      type="button"
                      class="btn btn-small"
                      {{on "click" (fn @controller.openRow row)}}
                    >
                      {{i18n "weixin_pay.admin.detail"}}
                    </button>
                  </td>
                </tr>
              {{/each}}
            </tbody>
          </table>
        {{else}}
          <p class="weixin-pay__empty">{{i18n "weixin_pay.admin.no_rows"}}</p>
        {{/if}}
      {{/if}}

      {{#if @controller.isRefunds}}
        {{#if @controller.rows.length}}
          <table class="d-table weixin-pay__table">
            <thead>
              <tr>
                <th>{{i18n "weixin_pay.admin.columns.created_at"}}</th>
                <th>{{i18n "weixin_pay.admin.columns.out_refund_no"}}</th>
                <th>{{i18n "weixin_pay.admin.columns.out_trade_no"}}</th>
                <th>{{i18n "weixin_pay.admin.columns.amount"}}</th>
                <th>{{i18n "weixin_pay.admin.columns.status"}}</th>
                <th>{{i18n "weixin_pay.admin.columns.operator"}}</th>
                <th></th>
              </tr>
            </thead>
            <tbody>
              {{#each @controller.rows as |refund|}}
                <tr>
                  <td>{{dFormatDate refund.created_at}}</td>
                  <td><code>{{refund.out_refund_no}}</code></td>
                  <td>{{refund.out_trade_no}}</td>
                  <td>{{refund.amount_refund_text}}</td>
                  <td>{{refund.status}}</td>
                  <td>
                    {{#if refund.operator_username}}
                      <a href="/u/{{refund.operator_username}}">
                        {{refund.operator_username}}
                      </a>
                    {{else}}
                      -
                    {{/if}}
                  </td>
                  <td>
                    <button
                      type="button"
                      class="btn btn-small"
                      {{on "click" (fn @controller.openRow refund)}}
                    >
                      {{i18n "weixin_pay.admin.detail"}}
                    </button>
                  </td>
                </tr>
              {{/each}}
            </tbody>
          </table>
        {{else}}
          <p class="weixin-pay__empty">{{i18n "weixin_pay.admin.no_rows"}}</p>
        {{/if}}
      {{/if}}

      {{#if @controller.isClientReports}}
        {{#if @controller.rows.length}}
          <table class="d-table weixin-pay__table">
            <thead>
              <tr>
                <th>{{i18n "weixin_pay.admin.columns.created_at"}}</th>
                <th>{{i18n "weixin_pay.admin.columns.user_id"}}</th>
                <th>{{i18n "weixin_pay.admin.columns.out_trade_no"}}</th>
                <th>{{i18n "weixin_pay.admin.columns.result"}}</th>
                <th>{{i18n "weixin_pay.admin.columns.err_code"}}</th>
                <th></th>
              </tr>
            </thead>
            <tbody>
              {{#each @controller.rows as |report|}}
                <tr>
                  <td>{{dFormatDate report.created_at}}</td>
                  <td>
                    {{#if report.username}}
                      <a href="/u/{{report.username}}">{{report.username}}</a>
                    {{else}}
                      {{report.user_id}}
                    {{/if}}
                  </td>
                  <td>{{report.out_trade_no}}</td>
                  <td>{{report.result}}</td>
                  <td>{{report.err_code}}</td>
                  <td>
                    <button
                      type="button"
                      class="btn btn-small"
                      {{on "click" (fn @controller.openRow report)}}
                    >
                      {{i18n "weixin_pay.admin.detail"}}
                    </button>
                  </td>
                </tr>
              {{/each}}
            </tbody>
          </table>
        {{else}}
          <p class="weixin-pay__empty">{{i18n "weixin_pay.admin.no_rows"}}</p>
        {{/if}}
      {{/if}}

      {{#if @controller.isApiLogs}}
        {{#if @controller.rows.length}}
          <table class="d-table weixin-pay__table">
            <thead>
              <tr>
                <th>{{i18n "weixin_pay.admin.columns.created_at"}}</th>
                <th>{{i18n "weixin_pay.admin.columns.action"}}</th>
                <th>{{i18n "weixin_pay.admin.columns.response_status"}}</th>
                <th>{{i18n "weixin_pay.admin.columns.error_code"}}</th>
                <th>{{i18n "weixin_pay.admin.columns.duration_ms"}}</th>
                <th>{{i18n "weixin_pay.admin.columns.order_id"}}</th>
                <th></th>
              </tr>
            </thead>
            <tbody>
              {{#each @controller.rows as |log|}}
                <tr>
                  <td>{{dFormatDate log.created_at}}</td>
                  <td>{{log.action}}</td>
                  <td>{{log.response_status}}</td>
                  <td>{{log.error_code}}</td>
                  <td>{{log.duration_ms}}</td>
                  <td>{{log.order_id}}</td>
                  <td>
                    <button
                      type="button"
                      class="btn btn-small"
                      {{on "click" (fn @controller.openRow log)}}
                    >
                      {{i18n "weixin_pay.admin.detail"}}
                    </button>
                  </td>
                </tr>
              {{/each}}
            </tbody>
          </table>
        {{else}}
          <p class="weixin-pay__empty">{{i18n "weixin_pay.admin.no_rows"}}</p>
        {{/if}}
      {{/if}}
    {{/unless}}

    {{#if @controller.isProducts}}
      <h3>{{i18n "weixin_pay.admin.products_heading"}}</h3>
      <table class="d-table weixin-pay__table">
        <thead>
          <tr>
            <th>{{i18n "weixin_pay.admin.columns.code"}}</th>
            <th>{{i18n "weixin_pay.admin.columns.name"}}</th>
            <th>{{i18n "weixin_pay.admin.columns.amount"}}</th>
            <th>{{i18n "weixin_pay.admin.columns.grant_group"}}</th>
            <th>{{i18n "weixin_pay.admin.columns.enabled"}}</th>
            <th></th>
          </tr>
        </thead>
        <tbody>
          {{#each @controller.products as |product|}}
            <tr>
              <td><code>{{product.code}}</code></td>
              <td>{{product.name}}</td>
              <td>{{product.amount_text}}</td>
              <td>
                {{#if product.grant_group_name}}
                  {{product.grant_group_name}}
                {{else}}
                  <span class="weixin-pay__missing">
                    {{i18n "weixin_pay.admin.no_group"}}
                  </span>
                {{/if}}
              </td>
              <td>{{product.enabled}}</td>
              <td>
                <button
                  type="button"
                  class="btn btn-small"
                  {{on "click" (fn @controller.editProduct product)}}
                >
                  {{i18n "weixin_pay.admin.edit"}}
                </button>
              </td>
            </tr>
          {{/each}}
        </tbody>
      </table>

      {{#if @controller.productDraft}}
        <div class="weixin-pay__product-editor">
          <h3>
            {{i18n "weixin_pay.admin.edit_product"}}
            <code>{{@controller.productDraft.code}}</code>
          </h3>
          <div class="weixin-pay__field">
            <label>{{i18n "weixin_pay.admin.fields.name"}}</label>
            <input
              type="text"
              value={{@controller.productDraft.name}}
              {{on "input" (fn @controller.updateProductField "name")}}
            />
          </div>
          <div class="weixin-pay__field">
            <label>{{i18n "weixin_pay.admin.fields.description"}}</label>
            <input
              type="text"
              value={{@controller.productDraft.description}}
              {{on "input" (fn @controller.updateProductField "description")}}
            />
          </div>
          <div class="weixin-pay__field">
            <label>{{i18n "weixin_pay.admin.fields.amount_yuan"}}</label>
            <input
              type="number"
              min="0"
              step="0.01"
              value={{@controller.productDraft.amountYuan}}
              {{on "input" (fn @controller.updateProductField "amountYuan")}}
            />
          </div>
          <div class="weixin-pay__field">
            <label>{{i18n "weixin_pay.admin.fields.grant_group"}}</label>
            <select {{on "change" @controller.updateProductGroup}}>
              <option
                value=""
                selected={{eq @controller.productDraft.grant_group_name ""}}
              >
                {{i18n "weixin_pay.admin.no_group"}}
              </option>
              {{#each @controller.groupOptions as |group|}}
                <option value={{group.name}} selected={{group.selected}}>
                  {{group.name}}
                </option>
              {{/each}}
            </select>
            <div class="control-instructions">
              {{i18n "weixin_pay.admin.fields.grant_group_hint"}}
            </div>
          </div>
          <div class="weixin-pay__field">
            <label>
              <input
                type="checkbox"
                checked={{@controller.productDraft.enabled}}
                {{on "change" @controller.updateProductEnabled}}
              />
              {{i18n "weixin_pay.admin.fields.enabled"}}
            </label>
          </div>
          <div class="weixin-pay__field">
            <label>{{i18n "weixin_pay.admin.fields.position"}}</label>
            <input
              type="number"
              value={{@controller.productDraft.position}}
              {{on "input" (fn @controller.updateProductField "position")}}
            />
          </div>
          <button
            type="button"
            class="btn btn-primary"
            {{on "click" @controller.saveProduct}}
          >
            {{i18n "weixin_pay.admin.save"}}
          </button>
        </div>
      {{/if}}
    {{/if}}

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
  </section>
</template>
