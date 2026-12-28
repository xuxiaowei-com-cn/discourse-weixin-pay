import Controller from "@ember/controller";
import { action } from "@ember/object";
import { tracked } from "@glimmer/tracking";
import { service } from "@ember/service";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import { i18n } from "discourse-i18n";

const API_BASE = "/admin/plugins/discourse-weixin-pay/api";

const TAB_ENDPOINTS = {
  orders: { endpoint: "orders", key: "orders" },
  notifications: { endpoint: "notifications", key: "notifications" },
  refunds: { endpoint: "refunds", key: "refunds" },
  client_reports: { endpoint: "client-reports", key: "client_reports" },
  api_logs: { endpoint: "api-logs", key: "api_logs" },
};

const TAB_IDS = [...Object.keys(TAB_ENDPOINTS), "products"];

function money(cents) {
  const value = Number(cents || 0) / 100;
  return `¥${value.toFixed(2)}`;
}

export default class AdminPluginsShowDiscourseWeixinPayController extends Controller {
  @service dialog;

  @tracked activeTab = "orders";
  @tracked rows = [];
  @tracked total = 0;
  @tracked page = 1;
  @tracked perPage = 30;
  @tracked query = "";
  @tracked loading = false;
  @tracked detail = null;
  @tracked detailJson = "";
  @tracked detailRowId = null;
  @tracked summary = { counts: {}, missing_settings: [] };
  @tracked products = [];
  @tracked groups = [];
  @tracked message = "";
  @tracked refundAmount = "";
  @tracked refundReason = "";
  @tracked productDraft = null;

  get tabs() {
    return TAB_IDS.map((id) => ({
      id,
      label: i18n(`weixin_pay.admin.tabs.${id}`),
      cssClass: this.activeTab === id ? "is-active" : "",
    }));
  }

  get isOrders() {
    return this.activeTab === "orders";
  }

  get isNotifications() {
    return this.activeTab === "notifications";
  }

  get isRefunds() {
    return this.activeTab === "refunds";
  }

  get isClientReports() {
    return this.activeTab === "client_reports";
  }

  get isApiLogs() {
    return this.activeTab === "api_logs";
  }

  get isProducts() {
    return this.activeTab === "products";
  }

  /**
   * 是否还允许发起退款：已支付且还有可退余额。
   *
   * 可退余额由服务端按「订单总额 − 待处理 / 处理中 / 成功 / 异常退款」计算，
   * 已经全额退款或退款处理中占满全部金额时不再显示退款表单。
   */
  get canRefund() {
    return Boolean(this.detail?.paid && Number(this.detail.refundable_amount || 0) > 0);
  }

  get totalPages() {
    return Math.max(1, Math.ceil(this.total / Math.max(this.perPage, 1)));
  }

  get groupOptions() {
    const current = this.productDraft?.grant_group_name || "";
    const names = this.groups.includes(current) || !current ? this.groups : [current, ...this.groups];
    return names.map((name) => ({ name, selected: name === current }));
  }

  setup(model) {
    this.summary = model.summary || { counts: {} };
    this.products = model.products || [];
    this.groups = model.groups || [];
    this.activeTab = "orders";
    this.page = 1;
    this.query = "";
    this.detail = null;
    this.detailJson = "";
    this.detailRowId = null;
    this.productDraft = null;
    this.loadRows();
  }

  async loadRows() {
    if (this.activeTab === "products") {
      return;
    }

    const config = TAB_ENDPOINTS[this.activeTab];
    this.loading = true;
    try {
      const data = await ajax(
        `${API_BASE}/${config.endpoint}.json?page=${this.page}&q=${encodeURIComponent(this.query || "")}`
      );
      this.rows = data[config.key] || [];
      this.total = data.total || 0;
      if (data.per_page) {
        this.perPage = data.per_page;
      }
    } catch (error) {
      popupAjaxError(error);
    } finally {
      this.loading = false;
    }
  }

  async refreshSummaryAndRows() {
    try {
      const [summary, productsData] = await Promise.all([
        ajax(`${API_BASE}/summary.json`),
        ajax(`${API_BASE}/products.json`),
      ]);
      this.summary = summary;
      if (productsData.products) {
        this.products = productsData.products;
      }
      await this.loadRows();
    } catch (error) {
      popupAjaxError(error);
    }
  }

  setDetail(detail) {
    this.detail = detail || null;
    this.detailJson = detail ? JSON.stringify(detail, null, 2) : "";
    this.detailRowId = detail ? detail.id : null;
    if (this.activeTab === "orders" && detail) {
      const remaining = Math.max(
        0,
        Number(
          detail.refundable_amount ??
            Number(detail.amount_total || 0) - Number(detail.refunded_amount || 0)
        )
      );
      this.refundAmount = remaining > 0 ? (remaining / 100).toFixed(2) : "";
      this.refundReason = "";
    }
  }

  clearDetail() {
    this.detailRowId = null;
    this.detail = null;
    this.detailJson = "";
    this.message = "";
  }

  @action
  selectTab(tab) {
    this.activeTab = tab;
    this.page = 1;
    this.query = "";
    this.clearDetail();
    if (tab === "products") {
      if (!this.productDraft && this.products.length > 0) {
        this.editProduct(this.products[0]);
      }
      return;
    }
    this.loadRows();
  }

  @action
  updateQuery(event) {
    this.query = event.target.value;
  }

  @action
  updateRefundAmount(event) {
    this.refundAmount = event.target.value;
  }

  @action
  updateRefundReason(event) {
    this.refundReason = event.target.value;
  }

  @action
  search() {
    this.page = 1;
    this.clearDetail();
    this.loadRows();
  }

  @action
  refreshAll() {
    this.refreshSummaryAndRows();
  }

  @action
  previousPage() {
    if (this.page > 1) {
      this.clearDetail();
      this.page -= 1;
      this.loadRows();
    }
  }

  @action
  nextPage() {
    if (this.page < this.totalPages) {
      this.clearDetail();
      this.page += 1;
      this.loadRows();
    }
  }

  @action
  async openRow(row) {
    this.message = "";
    if (this.activeTab === "notifications") {
      try {
        const data = await ajax(`${API_BASE}/notifications/${row.id}.json`);
        this.setDetail(data.notification);
      } catch (error) {
        popupAjaxError(error);
      }
      return;
    }
    if (this.activeTab === "api_logs") {
      try {
        const data = await ajax(`${API_BASE}/api-logs/${row.id}.json`);
        this.setDetail(data.api_log);
      } catch (error) {
        popupAjaxError(error);
      }
      return;
    }
    this.setDetail(row);
  }

  @action
  closeDetail() {
    this.clearDetail();
  }

  @action
  async queryOrder() {
    if (!this.detail) {
      return;
    }
    try {
      const data = await ajax(
        `${API_BASE}/orders/${encodeURIComponent(this.detail.out_trade_no)}/query.json`,
        { type: "POST" }
      );
      this.setDetail(data.order);
      this.message = i18n(
        data.order && data.order.paid
          ? "weixin_pay.admin.messages.order_queried_paid"
          : "weixin_pay.admin.messages.order_queried_unpaid"
      );
      await this.refreshSummaryAndRows();
    } catch (error) {
      popupAjaxError(error);
    }
  }

  @action
  closeOrder() {
    if (!this.detail) {
      return;
    }
    this.dialog.yesNoConfirm({
      message: i18n("weixin_pay.admin.confirm_close_order"),
      didConfirm: async () => {
        try {
          const data = await ajax(
            `${API_BASE}/orders/${encodeURIComponent(this.detail.out_trade_no)}/close.json`,
            { type: "POST" }
          );
          this.setDetail(data.order);
          this.message = i18n("weixin_pay.admin.messages.order_closed");
          await this.refreshSummaryAndRows();
        } catch (error) {
          popupAjaxError(error);
        }
      },
    });
  }

  @action
  refundOrder() {
    if (!this.detail) {
      return;
    }
    const amount = Math.round(Number(this.refundAmount) * 100);
    if (!Number.isFinite(amount) || amount <= 0) {
      this.message = i18n("weixin_pay.admin.messages.invalid_refund_amount");
      return;
    }

    this.dialog.yesNoConfirm({
      message: i18n("weixin_pay.admin.confirm_refund", { amount: money(amount) }),
      didConfirm: async () => {
        try {
          const data = await ajax(`${API_BASE}/refunds.json`, {
            type: "POST",
            data: {
              order_id: this.detail.id,
              amount_refund: amount,
              reason: this.refundReason || "",
            },
          });
          this.setDetail(data.order);
          this.message = i18n("weixin_pay.admin.messages.refund_created");
          await this.refreshSummaryAndRows();
        } catch (error) {
          popupAjaxError(error);
        }
      },
    });
  }

  @action
  async retryGrant() {
    const grant = this.detail?.grant;
    if (!grant) {
      return;
    }
    try {
      const data = await ajax(`${API_BASE}/grants/${grant.id}/retry.json`, {
        type: "POST",
      });
      this.setDetail(data.order);
      this.message = i18n("weixin_pay.admin.messages.grant_retried");
      await this.refreshSummaryAndRows();
    } catch (error) {
      popupAjaxError(error);
    }
  }

  @action
  async queryRefund() {
    if (!this.detail) {
      return;
    }
    try {
      const data = await ajax(`${API_BASE}/refunds/${this.detail.id}/query.json`, {
        type: "POST",
      });
      this.setDetail(data.refund);
      this.message = i18n("weixin_pay.admin.messages.refund_queried");
      await this.refreshSummaryAndRows();
      if (data.refund) {
        this.setDetail(data.refund);
      }
    } catch (error) {
      popupAjaxError(error);
    }
  }

  @action
  async retryRefund() {
    if (!this.detail) {
      return;
    }
    try {
      const data = await ajax(`${API_BASE}/refunds/${this.detail.id}/retry.json`, {
        type: "POST",
      });
      this.setDetail(data.refund);
      this.message = i18n("weixin_pay.admin.messages.refund_retried");
      await this.refreshSummaryAndRows();
      if (data.refund) {
        this.setDetail(data.refund);
      }
    } catch (error) {
      popupAjaxError(error);
    }
  }

  @action
  newProduct() {
    this.productDraft = {
      id: null,
      code: "",
      name: "",
      description: "",
      amountYuan: "",
      grant_group_name: "",
      enabled: false,
      position: 0,
    };
    this.message = "";
  }

  @action
  editProduct(product) {
    this.productDraft = {
      id: product.id,
      code: product.code,
      name: product.name,
      description: product.description,
      amountYuan: (Number(product.amount_total || 0) / 100).toFixed(2),
      grant_group_name: product.grant_group_name || "",
      enabled: !!product.enabled,
      position: product.position || 0,
    };
    this.message = "";
  }

  @action
  updateProductField(field, event) {
    if (!this.productDraft) {
      return;
    }
    this.productDraft[field] = event.target.value;
  }

  @action
  updateProductGroup(event) {
    if (this.productDraft) {
      this.productDraft.grant_group_name = event.target.value;
      this.productDraft = { ...this.productDraft };
    }
  }

  @action
  updateProductEnabled(event) {
    if (this.productDraft) {
      this.productDraft.enabled = event.target.checked;
      this.productDraft = { ...this.productDraft };
    }
  }

  @action
  async saveProduct() {
    if (!this.productDraft) {
      return;
    }
    const amount = Math.round(Number(this.productDraft.amountYuan) * 100);
    if (!Number.isFinite(amount) || amount <= 0) {
      this.message = i18n("weixin_pay.admin.messages.invalid_product_amount");
      return;
    }
    const isNew = !this.productDraft.id;
    try {
      const payload = {
        name: this.productDraft.name,
        description: this.productDraft.description,
        amount_total: amount,
        grant_group_name: this.productDraft.grant_group_name || "",
        enabled: this.productDraft.enabled,
        position: this.productDraft.position || 0,
      };
      if (isNew) {
        payload.code = this.productDraft.code;
      }
      const data = await ajax(
        `${API_BASE}/products${isNew ? "" : `/${this.productDraft.id}`}.json`,
        {
          type: isNew ? "POST" : "PATCH",
          data: payload,
        }
      );
      await this.refreshSummaryAndRows();
      this.editProduct(data.product);
      this.message = i18n(
        isNew
          ? "weixin_pay.admin.messages.product_created"
          : "weixin_pay.admin.messages.product_saved"
      );
    } catch (error) {
      popupAjaxError(error);
    }
  }

  money(cents) {
    return money(cents);
  }
}
