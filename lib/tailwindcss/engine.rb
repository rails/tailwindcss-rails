require "rails"

module Tailwindcss
  class Engine < ::Rails::Engine
    config.tailwindcss = ActiveSupport::OrderedOptions.new
    # Extra builds, as { input => output } paths relative to Rails.root, for example
    # { "app/assets/tailwind/admin.css" => "app/assets/builds/admin.css" }.
    config.tailwindcss.builds = {}
    # The folders whose changes rebuild the extra builds in watch mode. Nil uses Tailwindcss::Commands.watch_paths.
    config.tailwindcss.watch_paths = nil
    # The number of builds that run at the same time. Nil uses the number of processors.
    config.tailwindcss.jobs = nil

    initializer "tailwindcss.disable_generator_stylesheets" do
      Rails.application.config.generators.stylesheets = false
    end

    initializer "tailwindcss.exclude_asset_path", before: "propshaft.append_assets_path" do
      if Rails.application.config.assets.excluded_paths # the app may not be using Propshaft
        Rails.application.config.assets.excluded_paths << Rails.root.join("app/assets/tailwind")
      end
    end

    config.app_generators do |g|
      g.template_engine :tailwindcss
    end
  end
end
