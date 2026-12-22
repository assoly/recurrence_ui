require "test_helper"

class RecurrenceFormatterServiceTest < ActiveSupport::TestCase
  def formatter_for(event, **options)
    RecurrenceUi::RecurrenceFormatterService.new(event, options)
  end

  def plain_text(html)
    html.to_s.gsub(/<[^>]+>/, "")
  end

  test "hash-only formatter renders a one-time summary" do
    formatter = RecurrenceUi::RecurrenceFormatterService.new({ "rrules" => [] }, { locale: :en })
    assert_includes plain_text(formatter.to_s), "Does not repeat"
  end

  test "daily summary in English" do
    event = events(:daily_standup)
    assert_includes plain_text(formatter_for(event, locale: :en).to_s), "Every day"
  end

  test "weekly summary lists weekday names" do
    event = events(:weekly_review)
    text = plain_text(formatter_for(event, locale: :en).to_s)
    assert_includes text, "Every week on"
    assert_includes text, "Monday"
    assert_includes text, "Wednesday"
  end

  test "monthly by day of month summary uses ordinals" do
    rules = {
      "rrules" => [{
        "rule_type" => "IceCube::MonthlyRule", "interval" => 1,
        "validations" => { "day_of_month" => [1, 15] }
      }]
    }
    text = plain_text(RecurrenceUi::RecurrenceFormatterService.new(rules, { locale: :en }).to_s)
    assert_includes text, "1st"
    assert_includes text, "15th"
  end

  test "monthly by weekday summary uses nth weekday" do
    rules = {
      "rrules" => [{
        "rule_type" => "IceCube::MonthlyRule", "interval" => 1,
        "validations" => { "day_of_week" => { "1" => [1] } }
      }]
    }
    text = plain_text(RecurrenceUi::RecurrenceFormatterService.new(rules, { locale: :en }).to_s)
    assert_includes text, "1st Monday"
  end

  test "count termination is included in the summary" do
    rules = { "rrules" => [{ "rule_type" => "IceCube::DailyRule", "interval" => 1, "count" => 5 }] }
    text = plain_text(RecurrenceUi::RecurrenceFormatterService.new(rules, { locale: :en }).to_s)
    assert_includes text, "5 times"
  end

  test "until termination is included in the summary" do
    rules = { "rrules" => [{ "rule_type" => "IceCube::DailyRule", "interval" => 1, "until" => "2026-02-01" }] }
    text = plain_text(RecurrenceUi::RecurrenceFormatterService.new(rules, { locale: :en }).to_s)
    assert_includes text, "until"
    assert_includes text, "2026"
  end

  test "exceptions and additional dates are listed" do
    rules = {
      "rrules" => [{ "rule_type" => "IceCube::DailyRule", "interval" => 1 }],
      "exdates" => ["2026-01-06"],
      "rdates" => ["2026-01-20"]
    }
    text = plain_text(RecurrenceUi::RecurrenceFormatterService.new(rules, { locale: :en }).to_s)
    assert_includes text, "Except"
    assert_includes text, "Additional Dates"
    assert_includes text, "6 January 2026"
    assert_includes text, "20 January 2026"
  end

  test "summaries render without missing-translation markers in every supported locale" do
    event = events(:weekly_review)
    %i[en ru uk be ja].each do |locale|
      text = plain_text(formatter_for(event, locale: locale).to_s)
      assert text.present?, "expected summary for #{locale}"
      assert_no_match(/translation missing/i, text)
    end
  end

  test "formatter stores resolved time_zone and week_start" do
    formatter = formatter_for(events(:daily_standup), time_zone: "Asia/Tokyo", week_start: 1)
    assert_equal ActiveSupport::TimeZone["Asia/Tokyo"].name, formatter.time_zone
    assert_equal 1, formatter.week_start
  end

  test "formatted_duration renders minutes and dashes when absent" do
    assert_includes formatter_for(events(:daily_standup)).formatted_duration, "30 minutes"

    hash_only = RecurrenceUi::RecurrenceFormatterService.new({ "rrules" => [] })
    assert_equal "—", hash_only.formatted_duration

    no_duration = Event.new
    assert_equal "—", formatter_for(no_duration).formatted_duration
  end

  test "formatted_start_time includes date and time" do
    text = formatter_for(events(:daily_standup), locale: :en).formatted_start_time(:event)
    assert_includes text, "2026"
    assert_includes text, "09:00"
  end

  test "formatted_end_time shows only the time on the same day as start" do
    text = formatter_for(events(:daily_standup), locale: :en).formatted_end_time(:event)
    assert_equal "09:30", text
  end

  test "formatted times dash when the event has no times" do
    formatter = formatter_for(Event.new)
    assert_equal "—", formatter.formatted_start_time(:event)
    assert_equal "—", formatter.formatted_end_time(:event)
  end

  test "upcoming_occurrences returns start/end hashes" do
    results = formatter_for(events(:daily_standup)).upcoming_occurrences(2, :event)
    assert_equal 2, results.size
    assert results.all? { |r| r[:start_time].present? }
    assert results.all? { |r| r[:end_time].present? }
  end

  test "formatted_upcoming_occurrences returns strings" do
    results = formatter_for(events(:daily_standup)).formatted_upcoming_occurrences(2, :event)
    assert_equal 2, results.size
    assert results.all? { |r| r.is_a?(String) && r.present? }
  end

  test "format_date renders localized month names" do
    assert_equal "5 January 2026", RecurrenceUi::RecurrenceFormatterService.format_date("2026-01-05", :en)
    assert_equal "", RecurrenceUi::RecurrenceFormatterService.format_date(nil, :en)
  end

  test "TimeZoneFormatterService formats name and offset" do
    tokyo = Time.zone.parse("2026-01-05 09:00").in_time_zone("Asia/Tokyo")
    result = RecurrenceUi::TimeZoneFormatterService.call(tokyo, locale: :en)
    assert_includes result, "(+9)"
    assert_includes result, tokyo.time_zone.name
  end

  test "TimeZoneFormatterService returns offset for zone names" do
    result = RecurrenceUi::TimeZoneFormatterService.call("UTC", locale: :en)
    assert_includes result, "(+0)" 
  end
end
