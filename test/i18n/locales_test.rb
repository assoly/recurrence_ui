require "test_helper"

class LocalesTest < ActiveSupport::TestCase
  PLURAL_CATEGORIES = %w[zero one two few many other].freeze
  LOCALES_DIR = File.expand_path("../../config/locales", __dir__)

  def load_locale(locale)
    data = YAML.load_file(File.join(LOCALES_DIR, "recurrence_ui.#{locale}.yml"))
    flatten(data.fetch(locale.to_s))
  end

  GENDER_SEGMENTS = %w[male female neutral].freeze

  # Flattens nested hashes to "a.b.c" => leaf. Plural-category leaf segments
  # (one/other/two/few/many/zero) are normalized away because locales
  # legitimately differ in which plural forms they provide, as are gender
  # segments (male/female/neutral) under nth_names/ordinals, which only
  # gendered locales (ru/uk/be) have.
  def flatten(hash, prefix = nil, out = {})
    hash.each do |key, value|
      full = prefix ? "#{prefix}.#{key}" : key.to_s
      if value.is_a?(Hash)
        flatten(value, full, out)
      else
        segments = full.split(".").reject { |s| GENDER_SEGMENTS.include?(s) }
        segments.pop if PLURAL_CATEGORIES.include?(segments.last)
        out[segments.join(".")] = value
      end
    end
    out
  end

  def interpolation_keys(value)
    value.to_s.scan(/%\{([^}]+)\}/).flatten.sort
  end

  test "every supported locale has a translation file" do
    RecurrenceUi::Configuration::SUPPORTED_LOCALES.each do |locale|
      assert File.file?(File.join(LOCALES_DIR, "recurrence_ui.#{locale}.yml")),
             "missing locale file for #{locale}"
    end
  end

  test "all locales share the same key structure modulo plural forms" do
    by_locale = RecurrenceUi::Configuration::SUPPORTED_LOCALES.to_h { |l| [l, load_locale(l)] }
    reference_locale, reference = by_locale.first
    by_locale.each do |locale, keys|
      assert_equal reference.keys.sort, keys.keys.sort,
                   "#{locale} key structure differs from #{reference_locale}: " \
                   "missing=#{(reference.keys - keys.keys).inspect} extra=#{(keys.keys - reference.keys).inspect}"
    end
  end

  # Summary/ordinal templates legitimately interpolate different variables
  # per locale (e.g. English "%{count}" vs Russian "%{count_f}"). The
  # formatter always supplies count, count_f, until, weekdays, month and
  # days_of_month plus count for ordinals, so those keys are checked
  # against the supplied set instead of cross-locale equality.
  SUPPLIED_INTERPOLATIONS = %w[count count_f until weekdays month days_of_month list date].freeze

  test "shared keys use consistent interpolations across locales" do
    by_locale = RecurrenceUi::Configuration::SUPPORTED_LOCALES.to_h { |l| [l, load_locale(l)] }
    keys = by_locale.values.map(&:keys).reduce(:&)
    keys.each do |key|
      if key.start_with?("recurrence_ui.summary.", "recurrence_ui.ordinals")
        by_locale.each do |locale, values|
          extra = interpolation_keys(values[key]) - SUPPLIED_INTERPOLATIONS
          assert extra.empty?, "#{key} in #{locale} uses unsupplied interpolations: #{extra.inspect}"
        end
        next
      end

      expected = nil
      by_locale.each do |locale, values|
        current = interpolation_keys(values[key])
        expected ||= current
        assert_equal expected, current, "#{key} interpolations differ in #{locale}"
      end
    end
  end

  test "core keys actually translate in every supported locale" do
    RecurrenceUi::Configuration::SUPPORTED_LOCALES.each do |locale|
      %w[recurrence_ui.one_time recurrence_ui.labels.recurrence recurrence_ui.labels.duration].each do |key|
        translation = I18n.t(key, locale: locale)
        assert translation.present?, "expected #{key} in #{locale}"
        assert_no_match(/translation missing/i, translation)
      end
    end
  end
end
