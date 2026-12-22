require "test_helper"

class HasRecurrenceTest < ActiveSupport::TestCase
  VALID_DAILY = {
    "rrules" => [{ "rule_type" => "IceCube::DailyRule", "interval" => 1 }],
    "exdates" => [],
    "rdates" => []
  }.freeze

  setup do
    @original_end_time = RecurrenceUi.config.end_time
    @original_locale = I18n.locale
  end

  teardown do
    RecurrenceUi.config.end_time = @original_end_time
    I18n.locale = @original_locale
  end

  def build_event(attrs = {})
    Event.new({ title: "Test", recurrence_raw_rules: VALID_DAILY, time_zone: "UTC" }.merge(attrs))
  end

  test "fixture events are valid and load through the concern" do
    event = events(:daily_standup)
    assert event.valid?
    assert_equal "Daily standup", event.title
    assert_equal 1800, event.current_duration_seconds
  end

  test "field mapping is exposed on the class" do
    assert_equal :recurrence_raw_rules, Event.recurrence_rules_field
    assert_equal :start_at, Event.recurrence_start_time_field
    assert_equal :end_at, Event.recurrence_end_time_field
    assert_equal :duration, Event.recurrence_duration_field
    assert_equal :time_zone, Event.recurrence_time_zone_field
  end

  test "recurrence_permitted_params includes mapped and form fields" do
    params = Event.recurrence_permitted_params
    assert_includes params, :recurrence_raw_rules
    assert_includes params, :start_at
    assert_includes params, :end_at
    assert_includes params, :duration
    assert_includes params, :time_zone
    assert_includes params, :form_start_date
    assert_includes params, :form_duration_mode
  end

  test "rules getter returns default structure when blank" do
    event = Event.new
    assert_equal [], event.recurrence_raw_rules["rrules"]
    assert_equal "duration", event.recurrence_raw_rules["form_duration_mode"]
  end

  test "rules setter accepts a JSON string" do
    event = Event.new
    event.recurrence_raw_rules = '{"rrules":[{"rule_type":"IceCube::DailyRule","interval":2}]}'
    assert_equal 2, event.recurrence_raw_rules["rrules"].first["interval"]
  end

  test "rules setter accepts a hash and stringifies keys" do
    event = Event.new
    event.recurrence_raw_rules = { rrules: [{ rule_type: "IceCube::DailyRule" }] }
    assert_equal "IceCube::DailyRule", event.recurrence_raw_rules["rrules"].first["rule_type"]
  end

  test "malformed JSON assignment is a validation error, not silently dropped" do
    event = Event.new(title: "Bad JSON")
    event.recurrence_raw_rules = "{not json"
    assert_not event.valid?
    assert event.errors[:recurrence_raw_rules].any?
    assert_not event.save
  end

  test "valid daily rules save" do
    event = build_event(start_at: Time.zone.parse("2026-01-05 09:00"), duration: 3600)
    assert event.save
    assert event.persisted?
  end

  test "monthly-by-weekday rules save" do
    rules = {
      "rrules" => [{
        "rule_type" => "IceCube::MonthlyRule", "interval" => 1,
        "validations" => { "day_of_week" => { "1" => [1] } }
      }]
    }
    event = build_event(recurrence_raw_rules: rules, start_at: Time.zone.parse("2026-01-05 09:00"))
    assert event.valid?, "expected valid, got: #{event.errors.full_messages.join(', ')}"
  end

  test "bogus rule type is invalid" do
    rules = { "rrules" => [{ "rule_type" => "IceCube::BogusRule", "interval" => 1 }] }
    event = build_event(recurrence_raw_rules: rules)
    assert_not event.valid?
    assert event.errors[:recurrence_raw_rules].any?
  end

  test "invalid exdate is invalid" do
    rules = VALID_DAILY.merge("exdates" => ["not-a-date"])
    event = build_event(recurrence_raw_rules: rules)
    assert_not event.valid?
  end

  test "saving without form fields does not overwrite stored duration or end" do
    event = build_event(start_at: Time.zone.parse("2026-01-05 09:00"),
                        end_at: Time.zone.parse("2026-01-05 11:00"), duration: 7200)
    assert event.save

    event.title = "Renamed elsewhere"
    assert event.save

    event.reload
    assert_equal 7200, event.duration
    assert_equal Time.zone.parse("2026-01-05 11:00"), event.end_at
  end

  test "duration form fields write duration and end" do
    event = build_event
    event.form_start_date = "2026-01-05"
    event.form_start_time = "09:00"
    event.form_duration_mode = "duration"
    event.form_duration_days = "0"
    event.form_duration_hours = "2"
    event.form_duration_minutes = "30"

    assert event.save
    event.reload
    assert_equal 9000, event.duration
    assert_equal Time.zone.parse("2026-01-05 09:00"), event.start_at
    assert_equal Time.zone.parse("2026-01-05 11:30"), event.end_at
  end

  test "end_at form mode computes duration and uses configured default end time" do
    RecurrenceUi.config.end_time = nil # resolved_end_time falls back to 17:00
    event = build_event
    event.form_start_date = "2026-01-05"
    event.form_start_time = "09:00"
    event.form_duration_mode = "end_at"
    event.form_end_date = "2026-01-05"
    event.form_end_time = nil

    assert event.save
    event.reload
    assert_equal Time.zone.parse("2026-01-05 17:00"), event.end_at
    assert_equal 8 * 3600, event.duration
  end

  test "end_at before start is invalid" do
    event = build_event
    event.form_start_date = "2026-01-05"
    event.form_start_time = "17:00"
    event.form_duration_mode = "end_at"
    event.form_end_date = "2026-01-05"
    event.form_end_time = "09:00"

    assert_not event.valid?
  end

  test "stored end before start is invalid" do
    event = build_event(start_at: Time.zone.parse("2026-01-05 17:00"),
                        end_at: Time.zone.parse("2026-01-05 09:00"))
    assert_not event.valid?
  end

  test "negative duration is invalid" do
    event = build_event(duration: -60)
    assert_not event.valid?
    assert event.errors[:duration].any?
  end

  test "unparseable form start date is invalid" do
    event = build_event
    event.form_start_date = "not-a-date"
    assert_not event.valid?
  end

  test "schedule builds daily occurrences and skips exception dates" do
    rules = VALID_DAILY.merge("exdates" => ["2026-01-06"])
    event = build_event(recurrence_raw_rules: rules,
                        start_at: Time.zone.parse("2026-01-05 09:00"), duration: 1800)
    occurrences = event.schedule.next_occurrences(3, Time.zone.parse("2026-01-05 00:00"))
    assert_equal [5, 7, 8], occurrences.map(&:day)
  end

  test "schedule builds weekly occurrences on selected weekdays, skipping exdates" do
    event = events(:weekly_review)
    occurrences = event.schedule.next_occurrences(3, Time.zone.parse("2026-01-05 00:00"))
    # Mon Jan 5, Wed Jan 7, Mon Jan 12 is an exdate, so next is Wed Jan 14.
    assert_equal [5, 7, 14], occurrences.map(&:day)
    assert_equal [1, 3, 3], occurrences.map(&:wday)
  end

  test "upcoming_occurrences_in_zone converts to the application zone" do
    event = build_event(start_at: Time.zone.parse("2026-01-05 09:00 UTC"), duration: 1800)
    Time.use_zone("Asia/Tokyo") do
      occurrences = event.upcoming_occurrences_in_zone(1, Time.zone.parse("2026-01-04 00:00"), :application)
      assert_equal 18, occurrences.first.hour # 09:00 UTC == 18:00 JST
    end
  end

  test "event_time_zone comes from the column for persisted records" do
    tokyo_name = ActiveSupport::TimeZone["Asia/Tokyo"].name
    event = build_event(time_zone: tokyo_name, start_at: Time.zone.parse("2026-01-05 09:00"))
    assert event.save
    assert_equal tokyo_name, event.event_time_zone.name
    assert_equal "Asia/Tokyo", event.event_iana_time_zone
  end

  test "event_time_zone falls back to Time.zone when the column is blank" do
    event = build_event(time_zone: nil, start_at: Time.zone.parse("2026-01-05 09:00"))
    assert event.save
    assert_equal Time.zone.name, event.event_time_zone.name
  end

  test "recurrence_start_time is nil when no start field value is stored" do
    assert_nil build_event(start_at: nil).recurrence_start_time
  end

  test "current_duration_seconds is nil when duration is blank" do
    assert_nil build_event(duration: nil).current_duration_seconds
    assert_equal 60, build_event(duration: 60).current_duration_seconds
  end

  test "first_occurrence and rule delegate to the schedule" do
    event = build_event(start_at: Time.zone.parse("2026-01-05 09:00"))
    assert_equal Time.zone.parse("2026-01-05 09:00"), event.first_occurrence
    assert_kind_of IceCube::Rule, event.rule
  end

  test "formatted helpers delegate to the summary formatter" do
    event = events(:daily_standup)
    assert_includes event.formatted_duration, "minute"
    assert_includes event.formatted_start_time(:event), "09:00"
  end

  test "recurrence_summary is available without overriding to_s" do
    event = events(:daily_standup)
    assert_includes event.recurrence_summary, "Every day"
    assert_includes event.to_s, "Event"
    assert_not_includes event.to_s, "rui-meta-info"
  end
end
