import { ajax } from "discourse/lib/ajax";
import DiscourseRoute from "discourse/routes/discourse";
import { i18n } from "discourse-i18n";

const API_BASE = "/admin/plugins/discourse-weixin-pay/api";

export default class AdminPluginsShowDiscourseWeixinPayRoute extends DiscourseRoute {
  model() {
    return Promise.all([
      ajax(`${API_BASE}/summary.json`),
      ajax(`${API_BASE}/products.json`),
      ajax(`${API_BASE}/groups.json`),
    ]).then(([summary, products, groups]) => ({
      summary,
      products: products.products || [],
      groups: groups.groups || [],
    }));
  }

  titleToken() {
    return i18n("weixin_pay.title");
  }

  setupController(controller, model) {
    super.setupController(controller, model);
    controller.setup(model);
  }
}
