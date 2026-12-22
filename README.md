# Recurrence UI

**Recurrence UI** is a plug-and-play UI component library for Ruby on Rails that makes it easy to create, edit, and display human-readable recurrence rules for recurring events.

Built on top of [ice_cube](https://github.com/ice-cube-ruby/ice_cube), it provides reusable UI components powered by [ViewComponent](https://viewcomponent.org/).

[![Gem Version](https://img.shields.io/gem/v/recurrence_ui.svg)](https://rubygems.org/gems/recurrence_ui)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

## Features

- **Form integration:** Ready-to-use components for adding recurrence rule editors to model creation and editing forms.
- **Human-readable descriptions:** Converts `ice_cube` recurrence rules into readable descriptions.
- **Built-in internationalization:** Supports English (`en`), Russian (`ru`), Japanese (`ja`), Belarusian (`be`), and Ukrainian (`uk`).
- **Extensible translations:** Add new locales using standard YAML translation files.
- **Flexible time zones and week starts:** Configure time zones and the first day of the week.
- **Customizable styles:** Adjust the color palette using CSS custom properties (design tokens).
- **Light and dark themes:** Customize the appearance to match your application.
- **Flexible model attribute mapping:** Use custom database column names for recurrence rules, time zones, durations, and event start and end times.

## Requirements

Recurrence UI depends on the following components:

- **Ruby on Rails** >= 7.1, < 9.0
- **[ice_cube](https://github.com/ice-cube-ruby/ice_cube)** ~> 0.16
- **[ViewComponent](https://viewcomponent.org/)** ~> 3.0


## Installation and Configuration

### 1. Add the gem

Add Recurrence UI to your application's `Gemfile`:

```ruby
gem "recurrence_ui"
```

Install the dependencies:

```bash
bundle install
```

### 2. Automatic Installation (Recommended)

Run the installation generator:

```bash
bin/rails g recurrence_ui:install
```

The generator configures the necessary integration with your Rails application:

- Registers the Recurrence UI Stimulus controller in your application's Stimulus application.
- Adds the Recurrence UI stylesheet to your application's stylesheets.
- Creates the configuration initializer with default settings, if applicable.

The gem's Engine automatically makes its JavaScript, CSS assets, and translations available to the host application.

No additional Importmap configuration or manual locale loading is required.

### 3. Manual Installation (Alternative)

If you prefer to configure the integration yourself, follow these steps.

**Step 1. Create an initializer**

Create `config/initializers/recurrence_ui.rb`:

```ruby
RecurrenceUi.configure do |config|
  # General settings
  config.locale = :en
  config.time_zone = "UTC"
  config.week_start = 1

  # Default event values
  config.start_time = "09:00"
  config.end_time = "17:00"
  config.duration = 0

  # UI options
  config.enabled_rule_types = %w[
    daily
    weekly
    monthly_by_day_of_month
    monthly_by_weekday
    yearly_by_day_of_month
    yearly_by_weekday
  ]

  config.allow_multiple_rules = true

  config.show_duration = true
  config.show_start_date_time = true
  config.show_time_zone = true
  config.show_end_date_time = false
  config.show_exceptions = true
  config.show_rdates = true
  config.show_termination = true
end
```

**Step 2. Register the Stimulus controller**

Register the Recurrence UI controller in your application's Stimulus setup.

For example, in `app/javascript/controllers/index.js`:

```javascript
import RecurrenceUiController from "recurrence_ui"

application.register("recurrence-ui", RecurrenceUiController)
```

Use the controller's actual import path and identifier provided by the gem.

**Step 3. Import the stylesheet**

Make sure the stylesheet is included in your application's asset pipeline.

**Note:** Importmap paths, JavaScript assets, and locale files are provided by the gem's Engine. You do not need to configure them manually.
Add  stylesheet_link_tag for recurrence_ui mannualy in your application layout:

```html
<%= stylesheet_link_tag "recurrence_ui/application", "data-turbo-track": "reload" %>
```

## Configuration

Recurrence UI can be configured globally through `config/initializers/recurrence_ui.rb`.

The following settings are available:

### General settings

| Setting | Description |
|---|---|
| `locale` | Default interface locale (`:en`, `:ru`, `:uk`, `:be`, `:ja`). |
| `time_zone` | Default time zone. |
| `week_start` | First day of the week: `0` for Sunday or `1` for Monday. |
| `start_time` | Default event start time. |
| `end_time` | Default event end time. |
| `duration` | Default event duration in seconds. |

### UI settings

| Setting | Description |
|---|---|
| `enabled_rule_types` | Recurrence rule types available in the editor. |
| `allow_multiple_rules` | Allows multiple recurrence rules when `true`. |
| `show_duration` | Shows or hides duration fields. |
| `show_start_date_time` | Shows or hides start date and time fields. |
| `show_time_zone` | Shows or hides the time zone field. |
| `show_end_date_time` | Shows or hides end date and time fields. |
| `show_exceptions` | Shows or hides exception dates. |
| `show_rdates` | Shows or hides additional recurrence dates. |
| `show_termination` | Shows or hides recurrence termination settings. |

Component-level options can override the global configuration where supported.

## Model & Database Setup

You can generate a template model (such as Event) and include the recurrence concern (HasRecurrence), then create a migration with all fields supported by the gem. Field names are configurable in your model/concern, so adjust column names if your schema uses different conventions (for example, starts_at / ends_at / duration_seconds).

### Migration Examples (All Gem Fields)
#### PostgreSQL
```ruby
class CreateEvents < ActiveRecord::Migration[8.0]
  def change
    create_table :events do |t|
      t.string :title

      # Recurrence rules, schedule timing, and time zone
      t.jsonb :recurrence_raw_rules, default: {}, null: false
      t.datetime :start_at
      t.integer :duration # in seconds
      t.datetime :end_at
      t.string :time_zone # omit default: "UTC" so Time.zone fallbacks work on new records

      t.timestamps
    end

    add_index :events, :start_at
    add_index :events, :recurrence_raw_rules, using: :gin
  end
end
```
#### SQLite
```ruby
class CreateEvents < ActiveRecord::Migration[8.0]
  def change
    create_table :events do |t|
      t.string :title

      # Store schedule rules as :json (or :text) in SQLite
      t.json :recurrence_raw_rules, default: {}, null: false
      t.datetime :start_at
      t.integer :duration # in seconds
      t.datetime :end_at
      t.string :time_zone # omit default: "UTC" so Time.zone fallbacks work on new records

      t.timestamps
    end

    add_index :events, :start_at
  end
end
```

### Model Integration

Include `RecurrenceUi::HasRecurrence` in your model and configure the mapping between the gem's attributes and your database columns.

The recurrence rules attribute is required. Other attributes are optional and can be configured according to your application's database schema.

For example:

```ruby
class Event < ApplicationRecord
  include RecurrenceUi::HasRecurrence

  has_recurrence rules:      :recurrence_raw_rules,
                 start_time: :start_at,
                 end_time:   :end_at,
                 time_zone:  :time_zone,
                 duration:   :duration
end
```

You can configure different attribute names for different models:

```ruby
class Task < ApplicationRecord
  include RecurrenceUi::HasRecurrence

  has_recurrence rules:      :recurrence_data,
                 start_time: :due_date
end
```

The mapping format is:

```ruby
gem_attribute: :database_column
```

If an optional attribute is not configured, the gem can use its applicable default value where supported.

### Strong Parameters in Event Controller

Add the recurrence parameters to your controller's permitted parameters:

```ruby
def event_params
  params.require(:event).permit(
    # Other model parameters
    *Event.recurrence_permitted_params
  )
end
```

## View Integration

Render the recurrence editor inside a Rails form using `RecurrenceUi::RecurrencePickerComponent`:

```erb
<%= form_with model: @event do |form| %>
  <%= render RecurrenceUi::RecurrencePickerComponent.new(
    form: form,
    record: @event,
    locale: params[:locale],
    time_zone: params[:time_zone],
    week_start: params[:week_start]
  ) %>

  <%= form.submit "Save" %>
<% end %>
```

The component uses the application's global configuration by default.

You can also override supported component options when rendering it.

## Internationalization

Recurrence UI currently supports:

- English (`en`)
- Russian (`ru`)
- Ukrainian (`uk`)
- Belarusian (`be`)
- Japanese (`ja`)

### Adding a new locale

You can extend the interface with additional translations.

For example, to add German (`de`):

1. Create a translation file named `config/locales/recurrence_ui.de.yml` in your application.
2. Add the required translation keys, following the structure of the gem's existing locale files.
3. Use the new locale through your application's I18n configuration or pass it to the component.

The gem's Engine makes its built-in translations available automatically.

## Themes and Customization

Recurrence UI uses CSS custom properties (design tokens) to control its color palette.

You can override these properties in your application's stylesheet:

```css
:root {
  --rui-primary-bg: #2563eb;
}

/* Dark theme */
.dark,
[data-rui-theme="dark"] {
  --rui-bg-main: #1f2937;
  --rui-text-main: #f9fafb;
}
```
Use the CSS variables supported by the gem to customize its appearance.
Also you can find more variables in file of gem: 

```bash
recurrence_ui/app/assets/stylesheets/recurrence_ui/application.css
```

## Example Application

To see Recurrence UI in action, check out the [rails-recurrence-ui-dummy](https://github.com/assoly/rails-recurrence-ui-dummy) repository.

It demonstrates a fully configured Ruby on Rails application featuring:

- Database models with `HasRecurrence` integration.
- Form views using ViewComponent and Tailwind CSS.
- Initializer and internationalization setup.

## Contributing

Contributions, bug reports, and feature requests are welcome!

To get started:

1. Clone the repository.
2. Install the dependencies:

   ```bash
   bundle install
   ```

3. Run the test suite:

   ```bash
   bundle exec rake app:test
   ```

4. Create a branch, make your changes, and open a pull request.

Please make sure your changes are covered by tests where appropriate.

## Testing

Run the suite with:

```bash
bundle install
bundle exec rake app:test
```

Note: plain `rake test` does not run the engine's tests; `app:test` is the correct task. The dummy app provides an `Event` model and migrations used by the tests.

The suite covers:

- **Models & Concerns (`HasRecurrence`):** attribute mapping, JSON parsing, virtual form attributes, validations, and `IceCube::Schedule` generation.
- **Formatter Service:** human-readable summaries in all supported locales, smart date/time deduplication, and duration formatting.
- **Configuration:** locale, time zone, week start, rule type, and UI flag resolution.
- **ViewComponents:** the picker component's resolved options and helpers, plus an integration test that renders the component in a form and creates an event through it.
- **Generators:** the views generator copying the component template and partials.
- **Internationalization (I18n):** all locales share a consistent translation key structure (modulo plural forms and gendered ordinal subtrees) with consistent interpolations.
## FAQ
### 1. How can I display start time, end time, and upcoming occurrences in the user's time zone instead of the event's time zone?

Set Time.zone to the current user's time zone (for example, via a controller around_action using Time.use_zone(current_user.time_zone)), and pass :application (or the user's explicit time zone) as zone_type when formatting in RecurrenceFormatterService:

```Ruby
Time.use_zone(current_user.time_zone) do
  formatter = RecurrenceUi::RecurrenceFormatterService.new(event, locale: I18n.locale)

  formatter.formatted_start_time(:application, show_zone: true)
  formatter.formatted_end_time(:application, show_zone: true)
  formatter.formatted_upcoming_occurrences(5, :application, show_end_time: true, show_zone: true)
end
```
If you pass a specific zone object or string (such as current_user.time_zone) instead of :application, resolve_zone_type will also resolve it directly.

### 2. What happens if I hide the time zone field in the UI, but keep the column in the database and the field mapping in the model?

  **UI behavior:** Setting show_time_zone: false (or show_time_zone display flag to false) hides the time zone selector in RecurrencePickerComponent while keeping field-existence checks intact.

  **Model & fallback behavior:** Because the column and model field mapping still exist, methods that resolve the event's time zone can still inspect the attribute if present, and otherwise fall back cleanly to Time.zone / application defaults without raising missing-method or missing-column errors.

  **Saving records:** If the form does not submit a time_zone parameter, the attribute won't be overwritten by the form; if the column has no UTC default, new records will simply leave the column nil unless set elsewhere.

### 3. What can the gem display?

Depending on your configuration and display flags, the gem can render and format:

  **Form controls (RecurrencePickerComponent):**

    * Start date/time (_start_at)

    * Time zone selector (_time_zone)

    * Duration (_duration) and/or end date/time (_end_at), including switching between duration and end-time modes when both are enabled

    * Visual recurrence rule editor (single or multiple rules), raw JSON code editor, exception dates (exdates / exceptions), and additional dates (rdates / "also on" dates)

  ** Human-readable summaries and formatted schedules (RecurrenceFormatterService):**

    * Localized recurrence rule summaries (daily, weekly, monthly by weekday or day of month, yearly, one-time, count/until limits, exceptions, and extra dates)

    * Formatted start time, smart end time (showing only time when on the same day as start, or full date + time when on a different day), and formatted duration

    * Upcoming occurrences list (with optional end times and formatted time zone labels)

## License

Recurrence UI is available under the [MIT License](https://opensource.org/licenses/MIT).