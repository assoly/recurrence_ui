require "recurrence_ui"

module RecurrenceUi
  class Engine < ::Rails::Engine
    isolate_namespace RecurrenceUi

    # Assets: JavaScript and CSS
    initializer "recurrence_ui.assets" do |app|
      if app.config.respond_to?(:assets)
        app.config.assets.paths << root.join("app/javascript")
        app.config.assets.paths << root.join("app/assets/stylesheets")
        app.config.assets.precompile << "recurrence_ui/application.css" if app.config.assets.respond_to?(:precompile)
      end
    end

    # Importmap (only when the host app uses importmap-rails)
    initializer "recurrence_ui.importmap", before: "importmap" do |app|
      if app.config.respond_to?(:importmap) && app.config.importmap
        app.config.importmap.paths << root.join("config/importmap.rb")
        if app.config.importmap.respond_to?(:cache_sweepers)
          app.config.importmap.cache_sweepers << root.join("app/javascript")
        end
      end
    end

    # I18n locales
    initializer "recurrence_ui.locales" do |app|
      app.config.i18n.load_path += Dir[
        root.join("config", "locales", "*.{rb,yml}")
      ]
    end

    # ViewComponent / ActionView helpers: expose engine helpers to the HOST
    # app's controllers. `::` is required — bare ApplicationController would
    # resolve to RecurrenceUi::ApplicationController via lexical scope.
    config.to_prepare do
      if defined?(::ApplicationController) && ::ApplicationController.respond_to?(:helper)
        ::ApplicationController.helper(RecurrenceUi::Engine.helpers)
      end
    end
  end
end