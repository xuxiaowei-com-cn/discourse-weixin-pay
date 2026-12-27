# frozen_string_literal: true

module ::DiscourseWeixinPay
  class Engine < ::Rails::Engine
    engine_name PLUGIN_NAME
    isolate_namespace DiscourseWeixinPay
    config.autoload_paths << File.join(config.root, "lib")
  end
end
