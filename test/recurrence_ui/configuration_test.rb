require "test_helper"

class RecurrenceUiConfigurationTest < ActiveSupport::TestCase
  setup do
    @config = RecurrenceUi::Configuration.new
    @original_locale = I18n.locale
    @original_week_start = Date.beginning_of_week
  end

  teardown do
    I18n.locale = @original_locale
    Date.beginning_of_week = @original_week_start
  end

  # --- resolved_locale ---

  test "requested locale wins when supported" do
    assert_equal "ru", @config.resolved_locale(:ru)
  end

  test "falls back to I18n.locale when request is absent" do
    I18n.locale = :ja
    assert_equal "ja", @config.resolved_locale
  end

  test "unsupported ambient locale falls through to configured locale" do
    I18n.locale = :fr
    @config.locale = :ru
    assert_equal "ru", @config.resolved_locale
  end

  test "custom supported_locales are honored" do
    @config.supported_locales = %w[en de]
    @config.locale = :de
    I18n.locale = :de
    assert_equal "de", @config.resolved_locale
  end

  test "falls back to English when nothing supported is configured" do
    I18n.locale = :fr
    assert_equal "en", @config.resolved_locale
  end

  test "effective_supported_locales falls back to the built-in list when blank" do
    @config.supported_locales = []
    assert_equal RecurrenceUi::Configuration::SUPPORTED_LOCALES, @config.effective_supported_locales
  end

  # --- resolved_time_zone ---

  test "requested time zone wins" do
    assert_equal ActiveSupport::TimeZone["Asia/Tokyo"].name, @config.resolved_time_zone("Asia/Tokyo")
  end

  test "configured time zone wins over Time.zone" do
    @config.time_zone = "Asia/Tokyo"
    assert_equal ActiveSupport::TimeZone["Asia/Tokyo"].name, @config.resolved_time_zone
  end

  test "invalid configured zone falls through to Time.zone" do
    @config.time_zone = "Bogus/Zone"
    assert_equal Time.zone.name, @config.resolved_time_zone
  end

  test "invalid requested zone falls through to the next candidate" do
    @config.time_zone = "UTC"
    assert_equal ActiveSupport::TimeZone["UTC"].name, @config.resolved_time_zone("Bogus/Zone")
  end

  # --- resolved_week_start ---

  test "explicit week_start wins, including 0" do
    assert_equal 0, @config.resolved_week_start(0)
    assert_equal 1, @config.resolved_week_start(1)
    assert_equal 1, @config.resolved_week_start("monday")
  end

  test "configured week_start wins over Date.beginning_of_week" do
    @config.week_start = 1
    Date.beginning_of_week = :sunday
    assert_equal 1, @config.resolved_week_start
  end

  test "Date.beginning_of_week is the fallback when unconfigured" do
    Date.beginning_of_week = :monday
    assert_equal 1, @config.resolved_week_start
    Date.beginning_of_week = :sunday
    assert_equal 0, @config.resolved_week_start
  end

  test "invalid week_start falls back to the default" do
    assert_equal RecurrenceUi::Configuration::DEFAULT_WEEK_START, @config.resolved_week_start(9)
  end

  # --- resolved_enabled_rule_types ---

  test "enabled rule types filter invalid values and preserve order" do
    result = @config.resolved_enabled_rule_types(%w[weekly bogus daily])
    assert_equal %w[weekly daily], result
  end

  test "enabled rule types default to all types" do
    @config.enabled_rule_types = nil
    assert_equal RecurrenceUi::Configuration::ALL_RULE_TYPES, @config.resolved_enabled_rule_types
  end

  # --- scalar defaults ---

  test "resolved_duration honors explicit values including zero" do
    assert_equal 0, @config.resolved_duration(0)
    assert_equal 3600, @config.resolved_duration(3600)
    assert_equal RecurrenceUi::Configuration::DEFAULT_DURATION, @config.resolved_duration
  end

  test "resolved_start_time and resolved_end_time use config then defaults" do
    assert_equal "07:30", @config.resolved_start_time("07:30")
    assert_equal RecurrenceUi::Configuration::DEFAULT_START_TIME, @config.resolved_start_time
    assert_equal RecurrenceUi::Configuration::DEFAULT_END_TIME, @config.resolved_end_time

    @config.start_time = "08:00"
    assert_equal "08:00", @config.resolved_start_time
  end

  # --- boolean UI options ---

  test "boolean resolvers fall back to config when nil and cast otherwise" do
    assert_equal true, @config.resolved_show_duration(nil)
    assert_equal false, @config.resolved_show_duration(false)
    assert_equal true, @config.resolved_allow_multiple_rules(true)

    @config.show_duration = false
    assert_equal false, @config.resolved_show_duration(nil)
  end

  # --- singleton ---

  test "Configuration.configuration is the RecurrenceUi singleton" do
    assert_same RecurrenceUi.configuration, RecurrenceUi::Configuration.configuration
  end

  test "Configuration.configure configures the shared singleton" do
    original = RecurrenceUi.config.week_start
    begin
      RecurrenceUi::Configuration.configure { |c| c.week_start = 1 }
      assert_equal 1, RecurrenceUi.config.week_start
    ensure
      RecurrenceUi.config.week_start = original
    end
  end
end
