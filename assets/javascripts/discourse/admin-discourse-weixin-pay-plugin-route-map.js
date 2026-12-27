export default {
  resource: "admin.adminPlugins.show",

  path: "/plugins",

  map() {
    this.route("discourse-weixin-pay", { path: "weixin-pay" });
  },
};
