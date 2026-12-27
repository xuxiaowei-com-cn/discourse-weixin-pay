import { withPluginApi } from "discourse/lib/plugin-api";

export default {
  name: "discourse-weixin-pay-admin-plugin-configuration-nav",

  initialize(container) {
    const currentUser = container.lookup("service:current-user");
    if (!currentUser?.admin) {
      return;
    }

    withPluginApi((api) => {
      api.setAdminPluginIcon("discourse-weixin-pay", "credit-card");
      api.addAdminPluginConfigurationNav("discourse-weixin-pay", [
        {
          label: "weixin_pay.admin.nav_title",
          route: "adminPlugins.show.discourse-weixin-pay",
          description: "weixin_pay.admin.nav_description",
        },
      ]);
    });
  },
};
