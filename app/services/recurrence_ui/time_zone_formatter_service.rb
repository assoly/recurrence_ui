# app/services/recurrence_ui/time_zone_formatter_service.rb
module RecurrenceUi
  class TimeZoneFormatterService
    I18N_KEY = "recurrence_ui.time.formats.zone".freeze

    # @param source [Time, ActiveSupport::TimeWithZone, ActiveSupport::TimeZone, String]
    # @param locale [Symbol, String]
    # @param iana [Boolean] использовать ли IANA-имя (например, "Asia/Tokyo") вместо имени Rails ("Tokyo")
    def self.call(source, locale: I18n.locale, iana: false)
      new(source, locale: locale, iana: iana).call
    end

    def initialize(source, locale: I18n.locale, iana: false)
      @source = source
      @locale = locale
      @iana   = iana
    end

    def call
      zone, offset_seconds = extract_zone_and_offset(@source)
      return "" if zone.nil? && offset_seconds.nil?

      zone_name = resolve_zone_name(zone, @source)
      offset_str = format_offset(offset_seconds)

      I18n.t(
        I18N_KEY,
        locale: @locale,
        name: zone_name,
        offset: offset_str,
        default: "%{name} (%{offset})"
      )
    end

    private

    def extract_zone_and_offset(source)
      case source
      when ActiveSupport::TimeWithZone
        [source.time_zone, source.utc_offset]
      when Time, DateTime
        zone = source.respond_to?(:time_zone) ? source.time_zone : nil
        [zone, source.utc_offset]
      when ActiveSupport::TimeZone
        [source, source.utc_offset]
      when String, Symbol
        tz = ActiveSupport::TimeZone[source.to_s] || Time.find_zone(source.to_s)
        tz ? [tz, tz.utc_offset] : [nil, nil]
      else
        [nil, nil]
      end
    end

    def resolve_zone_name(zone, source)
      if zone
        @iana ? (zone.tzinfo&.name || zone.name) : zone.name
      elsif source.respond_to?(:zone) && source.zone.present?
        source.zone
      elsif source.respond_to?(:strftime)
        source.strftime("%Z")
      else
        source.to_s
      end
    end

    def format_offset(offset_seconds)
      return "" if offset_seconds.nil?

      sign = offset_seconds >= 0 ? "+" : "-"
      total_minutes = offset_seconds.abs / 60
      hours = total_minutes / 60
      minutes = total_minutes % 60

      if minutes.zero?
        "#{sign}#{hours}" # например: +9, +3, -5
      else
        format("%s%d:%02d", sign, hours, minutes) # например: +5:30
      end
    end
  end
end