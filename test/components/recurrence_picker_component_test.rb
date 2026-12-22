require "test_helper"

class RecurrencePickerComponentTest < ActiveSupport::TestCase
  setup do
    @event = events(:daily_standup)
  end

  def build_component(record = @event, **options)
    RecurrenceUi::RecurrencePickerComponent.new(record: record, **options)
  end

  test "resolves defaults from the global configuration" do
    component = build_component
    assert_includes RecurrenceUi::Configuration::SUPPORTED_LOCALES, component.locale.to_s
    assert_includes component.enabled_rule_types, "daily"
    assert_equal true, component.allow_multiple_rules
    assert_equal true, component.show_duration
  end

  test "component options override the global configuration" do
    component = build_component(show_duration: false, allow_multiple_rules: false, enabled_rule_types: %w[weekly bogus])
    assert_equal false, component.show_duration
    assert_equal false, component.allow_multiple_rules
    assert_equal %w[weekly], component.enabled_rule_types
  end

  test "field accessors read the record class mapping" do
    component = build_component
    assert_equal :recurrence_raw_rules, component.field_name
    assert_equal :start_at, component.start_time_field
    assert_equal :end_at, component.end_time_field
    assert_equal :duration, component.duration_field
    assert_equal :time_zone, component.time_zone_field
  end

  test "show predicates require both the flag and a mapped field" do
    assert build_component.show_duration?
    assert_not build_component(show_duration: false).show_duration?

    bare = Struct.new(:recurring_rules).new({})
    assert_not build_component(bare).show_duration?
    assert_not build_component(bare).show_start_date_time?
  end

  test "days_for_ui rotates by week_start" do
    assert_equal [0, 1, 2, 3, 4, 5, 6], build_component(week_start: 0).days_for_ui
    assert_equal [1, 2, 3, 4, 5, 6, 0], build_component(week_start: 1).days_for_ui
  end

  test "current_rule_type detects daily, weekly, and monthly-by-weekday" do
    assert_equal "daily", build_component.current_rule_type
    assert_equal "weekly", build_component(events(:weekly_review)).current_rule_type

    monthly = Event.new(recurrence_raw_rules: {
                          "rrules" => [{
                            "rule_type" => "IceCube::MonthlyRule",
                            "validations" => { "day_of_week" => { "1" => [1] } }
                          }]
                        })
    assert_equal "monthly_by_weekday", build_component(monthly).current_rule_type
  end

  test "current_rule_type is never for blank rules" do
    assert_equal "never", build_component(Event.new).current_rule_type
  end

  test "rule_options excludes never and translates labels" do
    values = build_component.rule_options.map(&:last)
    assert_not_includes values, "never"
    assert_includes values, "daily"
    assert build_component.rule_options.all? { |label, _value| label.present? }
  end

  test "initial duration helpers decompose the stored duration" do
    event = Event.new(duration: (1 * 86_400) + (1 * 3600) + 61)
    component = build_component(event)
    assert_equal 1, component.initial_form_duration_days
    assert_equal 1, component.initial_form_duration_hours
    assert_equal 1, component.initial_form_duration_minutes
  end

  test "initial duration helpers default to one hour when duration is blank" do
    component = build_component(Event.new(duration: nil))
    assert_equal 0, component.initial_form_duration_days
    assert_equal 1, component.initial_form_duration_hours
    assert_equal 0, component.initial_form_duration_minutes
  end

  test "initial_form_duration_mode reads the saved mode" do
    event = Event.new(recurrence_raw_rules: { "form_duration_mode" => "end_at" })
    assert_equal :end_at, build_component(event).initial_form_duration_mode
    assert_equal :duration, build_component(Event.new).initial_form_duration_mode
  end

  test "selected_time_zone_name uses the persisted record value" do
    event = events(:weekly_review)
    assert_equal ActiveSupport::TimeZone["UTC"].name, build_component(event).selected_time_zone_name
  end

  test "recurrence_summary renders the formatter output for the record rules" do
    summary = build_component.recurrence_summary
    assert_includes summary, "Every day"
  end

  test "recurrence_summary works for records without event_time_zone" do
    bare = Struct.new(:recurring_rules).new(
      { "rrules" => [{ "rule_type" => "IceCube::DailyRule", "interval" => 1 }] }
    )
    summary = build_component(bare).recurrence_summary
    assert_includes summary, "Every day"
  end

  test "months_for_ui returns twelve localized months" do
    months = build_component.months_for_ui
    assert_equal 12, months.size
    assert_equal (1..12).to_a, months.map(&:last)
    assert months.all? { |label, _value| label.present? }
  end

  test "nth_weeks includes the last-week option" do
    values = build_component.nth_weeks.map(&:first)
    assert_equal [1, 2, 3, 4, 5, -1], values
  end
end
