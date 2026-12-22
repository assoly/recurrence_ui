# app/components/recurrence_ui/recurrence_picker_component.rb
module RecurrenceUi
  class RecurrencePickerComponent < ViewComponent::Base
    include ActionView::Helpers::TranslationHelper
    attr_reader( 
        :record, 
        :i18n_prefix, 
        :identifier, 
        :locale, 
        :time_zone, 
        :week_start,
        :start_time,
        :end_time,
        :duration, 
        :enabled_rule_types,
        # UI display options
        :allow_multiple_rules, #show multiple rules in the UI if false - you can only have one rule at a time
        :show_duration, # show duration field in the UI
        :show_start_date_time, # show start time field in the UI
        :show_end_date_time, # show end time (for  one occurrence) field in the UI
        :show_exceptions, # show exception dates field in the UI
        :show_rdates, # show additional date field in the UI
        :show_termination, # show termination field in the UI (end date or count of occurrences)
        :show_time_zone # show time zone field in the UI  
    )

    def initialize(
      record:,
      form: nil,
      i18n_prefix: 'recurrence_ui',
      locale: nil,
      time_zone: nil,
      week_start: nil,
      start_time: nil,
      end_time: nil,
      duration: nil,
      # selected rule types for the UI, if not specified - all types will be shown
      enabled_rule_types: nil,
      # UI display options
      allow_multiple_rules: nil,
      show_duration: nil,
      show_start_date_time: nil,
      show_end_date_time: nil,
      show_exceptions: nil,
      show_rdates: nil,
      show_termination: nil,
      show_time_zone: nil
    )
      @raw_form    = form
      @record      = record
      @i18n_prefix = i18n_prefix
      @identifier  = "recurrence-ui"

      # Resolve enabled_rule_types considering allowed values and order preservation
      @enabled_rule_types = RecurrenceUi.config.resolved_enabled_rule_types(enabled_rule_types)

      # Resolve environment configuration fallbacks
      @locale     = RecurrenceUi.config.resolved_locale(locale)
      @time_zone  = RecurrenceUi.config.resolved_time_zone(time_zone)
      @week_start = RecurrenceUi.config.resolved_week_start(week_start)
      @start_time = RecurrenceUi.config.resolved_start_time(start_time)
      @duration = RecurrenceUi.config.resolved_duration(duration)
      @end_time = RecurrenceUi.config.resolved_end_time(end_time)

      # Resolve UI display options with fallbacks
      @allow_multiple_rules = RecurrenceUi.config.resolved_allow_multiple_rules(allow_multiple_rules)
      @show_duration = RecurrenceUi.config.resolved_show_duration(show_duration)
      @show_start_date_time = RecurrenceUi.config.resolved_show_start_date_time(show_start_date_time)
      @show_end_date_time = RecurrenceUi.config.resolved_show_end_date_time(show_end_date_time)
      @show_exceptions = RecurrenceUi.config.resolved_show_exceptions(show_exceptions)
      @show_rdates = RecurrenceUi.config.resolved_show_rdates(show_rdates)
      @show_termination = RecurrenceUi.config.resolved_show_termination(show_termination)
      @show_time_zone = RecurrenceUi.config.resolved_show_time_zone(show_time_zone)

      log_configuration_details if Rails.env.development?
    end
    def field_name
      @field_name ||= if record.class.respond_to?(:recurrence_rules_field)
        record.class.recurrence_rules_field
      else
        RecurrenceUi.config.default_recurring_rules_field
      end
    end
    def form
      @form ||= @raw_form || ActionView::Helpers::FormBuilder.new(
        record_name,
        record,
        helpers,
        {}
      )
    end
    # --- Динамические хелперы для вычисления начальных значений длительности ---
    # Вычисляет количество дней длительности из записи
    def initial_form_duration_days
      dur = record.public_send(duration_field).to_i
      return 0 if dur <= 0
      (dur / 1.day).to_i
    end

    # Вычисляет оставшиеся часы длительности
    def initial_form_duration_hours
      dur = record.public_send(duration_field).to_i
      return 1 if dur <= 0 # дефолтное значение, если пусто
      ((dur % 1.day) / 1.hour).to_i
    end

    # Вычисляет оставшиеся минуты длительности
    def initial_form_duration_minutes
      dur = record.public_send(duration_field).to_i
      return 0 if dur <= 0
      ((dur % 1.hour) / 1.minute).to_i
    end

    # Определяет, какая радиокнопка должна быть выбрана при открытии формы (:duration или :end_at)
    def initial_form_duration_mode
      saved_mode = rules[:form_duration_mode]
      return saved_mode.to_sym if saved_mode.present?

      :duration # дефолт
    end

    # Есть ли настройка для отображения поля в форме и есть ли поле в базе
    # Для полей: стартовое время и дата, временная зона, длительность, время и дата окончания.

    def show_start_date_time?
      return false unless @show_start_date_time

      start_time_field.present? && record.respond_to?(start_time_field)
    end

    def show_duration?
      return false unless @show_duration

      duration_field.present? && record.respond_to?(duration_field)
    end

    def show_end_date_time?
      return false unless @show_end_date_time

      end_time_field.present? && record.respond_to?(end_time_field)
    end

    def show_time_zone?
      return false unless @show_time_zone

      time_zone_field.present? && record.respond_to?(time_zone_field)
    end

    # Проверяем новая запись или уже из базы, для новой записи
    # Берём значение из настроек компонента, если передано или из зоны приложения
    # Для существующей записи - проверяем есть ли поле в базе и заполнено ли и если нет
    # берём значения из настроек компонента или приложения. Возвращаем зону в формате для селекта.
    def selected_time_zone_name
      raw_tz = if record.respond_to?(:new_record?) && record.new_record?
        time_zone.presence || Time.zone&.name
      else
        record_tz = time_zone_field.present? && record.respond_to?(time_zone_field) ? record.public_send(time_zone_field).presence : nil
        record_tz || time_zone.presence || Time.zone&.name
      end

      return nil if raw_tz.blank?
      return raw_tz.name if raw_tz.respond_to?(:name)

      zone = ActiveSupport::TimeZone[raw_tz] ||
            ActiveSupport::TimeZone.all.find { |z| z.tzinfo.name == raw_tz.to_s || z.name == raw_tz.to_s }

      zone&.name || raw_tz.to_s
    end

    def iana_time_zone_name(zone_value)
      return nil if zone_value.blank?

      zone = zone_value.is_a?(ActiveSupport::TimeZone) ? zone_value : ActiveSupport::TimeZone[zone_value.to_s]
      zone&.tzinfo&.name || zone_value.to_s
    end
    
    # --- Динамические хелперы для имён полей из модели ---

    def start_time_field
      @start_time_field ||= record.class.respond_to?(:recurrence_start_time_field) ? record.class.recurrence_start_time_field : nil
    end

    def end_time_field
      @end_time_field ||= record.class.respond_to?(:recurrence_end_time_field) ? record.class.recurrence_end_time_field : nil
    end
    # Возвращает начало события в часовом поясе самого события.

    def duration_field
      @duration_field ||= record.class.respond_to?(:recurrence_duration_field) ? record.class.recurrence_duration_field : nil
    end
    def time_zone_field
      @time_zone_field ||= record.class.respond_to?(:recurrence_time_zone_field) ? record.class.recurrence_time_zone_field : nil
    end

    def rules
      @rules ||= begin
        raw = record.respond_to?(field_name) ? record.public_send(field_name) : nil
        parsed = if raw.is_a?(String)
                   begin
                     JSON.parse(raw)
                   rescue JSON::ParserError => e
                     Rails.logger.warn("[RecurrenceUi] Ignoring malformed rules JSON: #{e.message}") if defined?(Rails) && Rails.logger
                     {}
                   end
                 else
                   raw
                 end
        (parsed.is_a?(Hash) ? parsed : {}).with_indifferent_access
      end
    end

    def rules_json
      rules.to_json
    end

    # The single rule the server-rendered (non-JS) initial state is based on:
    # either a top-level rule hash or the first entry of an "rrules" list.
    def current_rule
      @current_rule ||= if rules[:rule_type].present?
                          rules
                        elsif rules[:rrules].is_a?(Array) && rules[:rrules].first.is_a?(Hash)
                          rules[:rrules].first.with_indifferent_access
                        end
    end

    def current_rule_type
      raw_type = current_rule&.dig(:rule_type).to_s.demodulize.underscore.gsub('_rule', '')
      return 'never' if raw_type.blank? || raw_type == 'never'

      if %w[monthly yearly].include?(raw_type)
        sub_type = validations[:day_of_week].present? ? 'by_weekday' : 'by_day_of_month'
        "#{raw_type}_#{sub_type}"
      else
        raw_type
      end
    end

    def validations           = current_rule&.dig(:validations) || rules[:validations] || {}
    def initial_interval      = current_rule&.dig(:interval) || rules[:interval] || 1
    def selected_weekly_days  = (validations[:day] || []).map(&:to_i)
    def selected_monthly_days = (validations[:day_of_month] || []).map(&:to_i)
    def selected_nth_days     = validations[:day_of_week] || {}

    # Uses the pre-resolved @enabled_rule_types directly without re-resolving
    def rule_options
      enabled_rule_types.reject { |type| type == 'never' }.map do |type|
        [I18n.t("#{i18n_prefix}.types.#{type}", locale: locale), type]
      end
    end

    def days_for_ui
      shift = (week_start == 1) ? 1 : 0
      (0..6).to_a.rotate(shift)
    end

    def months_for_ui
      I18n.with_locale(locale) do
        (1..12).map { |m| [I18n.t("#{i18n_prefix}.date.month_names", default:  I18n.t("recurrence_ui.date.month_names"))[m], m] }
      end
    end

    def nth_weeks
      I18n.with_locale(locale) do
        [1, 2, 3, 4, 5, -1].map do |n| 
          label = if n == -1
            I18n.t("#{i18n_prefix}.last", default: "last")
          else
            I18n.t("#{i18n_prefix}.nth_weeks.#{n}", default: "#{n}th")
          end
          [n, label]
        end
      end
    end

    def recurrence_summary
      rule_hash = rules
      return "" if rule_hash.blank?

      zone = record.respond_to?(:event_time_zone) ? record.event_time_zone : time_zone

      RecurrenceUi::RecurrenceFormatterService.new(
        rule_hash,
        locale: locale,
        time_zone: zone,
        week_start: week_start
      ).to_s
    end

    private

    def record_name
      record.respond_to?(:model_name) ? record.model_name.param_key : :record
    end

    def log_configuration_details
      Rails.logger.debug("[RecurrenceUi] Locale: #{locale} | TimeZone: #{time_zone} | WeekStart: #{week_start}")
    end
  end
end