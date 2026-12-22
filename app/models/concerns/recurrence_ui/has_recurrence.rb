module RecurrenceUi
  module HasRecurrence
    extend ActiveSupport::Concern

    included do
      # Только поле правил имеет разумный дефолт, остальные по умолчанию nil (отключены)
      class_attribute :recurrence_rules_field,      default: :recurring_rules
      class_attribute :recurrence_start_time_field, default: nil
      class_attribute :recurrence_end_time_field,   default: nil
      class_attribute :recurrence_time_zone_field,  default: nil
      class_attribute :recurrence_duration_field,   default: nil

      attr_accessor :form_start_date, :form_start_time, 
                    :form_duration_mode, :form_duration_days, :form_duration_hours, :form_duration_minutes, 
                    :form_end_date, :form_end_time

      before_save :process_recurrence_time_attributes
      validate :validate_recurrence_rules
    end

    class_methods do
      # DSL для явной конфигурации полей модели.
      def has_recurrence(rules: nil, start_time: nil, end_time: nil, time_zone: nil, duration: nil)
        self.recurrence_rules_field      = rules      if rules.present?
        self.recurrence_start_time_field = start_time if start_time.present?
        self.recurrence_end_time_field   = end_time   if end_time.present?
        self.recurrence_time_zone_field  = time_zone  if time_zone.present?
        self.recurrence_duration_field   = duration   if duration.present?

        field_name = recurrence_rules_field.to_s

        define_method(field_name) do
          raw_val = safe_read_attribute(field_name)
          return { 'form_duration_mode' => 'duration', 'rrules' => [] }.with_indifferent_access if raw_val.blank?

          parsed = if raw_val.is_a?(Hash)
                     raw_val.with_indifferent_access
                   elsif raw_val.is_a?(String)
                     begin
                       parsed_json = JSON.parse(raw_val)
                       @recurrence_rules_parse_error = !parsed_json.is_a?(Hash)
                     rescue JSON::ParserError
                       @recurrence_rules_parse_error = true
                       parsed_json = {}
                     end
                     parsed_json.is_a?(Hash) ? parsed_json.with_indifferent_access : {}.with_indifferent_access
                   else
                     {}
                   end

          parsed[:form_duration_mode] ||= 'duration'
          parsed
        end

        define_method("#{field_name}=") do |value|
          parsed_value = case value
                         when String
                           begin
                             parsed = JSON.parse(value)
                             @recurrence_rules_parse_error = !parsed.is_a?(Hash)
                             parsed.is_a?(Hash) ? parsed : {}
                           rescue JSON::ParserError
                             @recurrence_rules_parse_error = true
                             {}
                           end
                         when Hash, ActionController::Parameters
                           @recurrence_rules_parse_error = false
                           value.to_h
                         else
                           @recurrence_rules_parse_error = value.present?
                           {}
                         end

          unless parsed_value.is_a?(Hash)
            @recurrence_rules_parse_error = true
            parsed_value = {}
          end

          safe_write_attribute(field_name, parsed_value.deep_stringify_keys)
        end
      end

      def recurrence_permitted_params
        params = [recurrence_rules_field.to_sym]
        params << recurrence_start_time_field.to_sym if recurrence_start_time_field.present?
        params << recurrence_end_time_field.to_sym if recurrence_end_time_field.present?
        params << recurrence_time_zone_field.to_sym if recurrence_time_zone_field.present?
        params << recurrence_duration_field.to_sym if recurrence_duration_field.present?
        
        params + [
          :form_start_date, :form_start_time,
          :form_duration_mode, :form_duration_days, :form_duration_hours, :form_duration_minutes,
          :form_end_date, :form_end_time
        ]
        end
      end

      def summary(options = {})
        RecurrenceFormatterService.new(self, options)
      end

      # --- Instance Methods с защитой от отсутствующих полей ---

      def recurrence_raw_rules
        public_send(self.class.recurrence_rules_field)
      end
    
         # Определяет часовой пояс события.
      def event_time_zone
        attr = self.class.recurrence_time_zone_field
        attr_tz_name = if attr.present? && respond_to?(attr)
          public_send(attr).presence
        end

        zone_name = if respond_to?(:new_record?) && new_record?
          # Для новой записи: сначала текущая зона приложения (Time.zone),
          # затем значение из поля (если оно задано/переопределено), затем конфиг Rails
          Time.zone&.name.presence || attr_tz_name || Rails.application.config.time_zone
        else
          # Для существующей записи: сначала значение из поля записи,
          # затем Time.zone, затем конфиг Rails
          attr_tz_name || Time.zone&.name.presence || Rails.application.config.time_zone
        end

        ActiveSupport::TimeZone[zone_name] ||
          Time.zone ||
          ActiveSupport::TimeZone[Rails.application.config.time_zone]
      end
      def event_iana_time_zone
        tz = event_time_zone
        tz&.tzinfo&.name
      end
    
      def recurrence_start_time
        attr = self.class.recurrence_start_time_field
        return nil unless attr.present?

        raw_start = safe_read_attribute(attr)
        return nil unless raw_start.present? # <--- если в базе пусто, возвращаем nil

        raw_start.in_time_zone(event_time_zone)
      end

      def recurrence_end_time #возвращает Time в часовом поясе события, либо nil, если поле не настроено или не существует у модели
        attr = self.class.recurrence_end_time_field
        return nil unless attr.present?

        raw_end = safe_read_attribute(attr)
        return nil unless raw_end.present?

        raw_end.in_time_zone(event_time_zone)
      end

      def start_time_in_zone(zone_type = :event)
        return nil unless recurrence_start_time
        time_in_zone(recurrence_start_time, zone_type)
      end

      def end_time_in_zone(zone_type = :event)
        return nil unless recurrence_end_time
        time_in_zone(recurrence_end_time, zone_type)
      end

    def current_duration_seconds
      attr = self.class.recurrence_duration_field
      return nil unless attr.present? && respond_to?(attr)

      val = safe_read_attribute(attr)
      val.present? ? val.to_i : nil # Возвращаем nil, если в базе пусто, а не 0
    end

    # Сборка IceCube (остается без изменений, так как опирается на безопасные методы выше)
    def schedule(start_time_override = nil)
      base_time = start_time_override || recurrence_start_time || Time.current.in_time_zone(event_time_zone)
      s = IceCube::Schedule.new(base_time)

      dur = current_duration_seconds
      s.duration = dur if dur.present? && dur > 0

      raw_data = recurrence_raw_rules
      return s if raw_data.blank?

      raw_data = raw_data.deep_stringify_keys if raw_data.is_a?(Hash)
      rules_array = raw_data['rrules'] || (raw_data['rule_type'] ? [raw_data] : [])

      rules_array.each do |rule_hash|
        next if rule_hash.blank? || !rule_hash.is_a?(Hash)

        if rule_hash['rule_type'] == 'IceCube::MonthlyRule' &&
           rule_hash.dig('validations', 'day_of_week').is_a?(Hash)
          
          rule_hash['validations']['day_of_week'] = rule_hash['validations']['day_of_week'].transform_values do |days|
            Array(days).map { |day| day.to_i == 0 ? 7 : day.to_i }
          end
        end

        begin
          r = IceCube::Rule.from_hash(rule_hash)
          if respond_to?(:repeat_until) && repeat_until.present? && !rule_hash['until']
            r = r.until(repeat_until.in_time_zone(event_time_zone).end_of_day)
          end
          s.add_recurrence_rule(r)
        rescue StandardError => e
          Rails.logger.error "[RecurrenceUi] Error building IceCube::Rule: #{e.message}"
        end
      end

      Array(raw_data['exdates']).each do |exdate|
        next if exdate.blank?
        parsed_date = Date.parse(exdate.to_s) rescue nil
        next unless parsed_date

        exact_datetime = base_time.change(year: parsed_date.year, month: parsed_date.month, day: parsed_date.day)
        s.add_exception_time(exact_datetime)
      end

      Array(raw_data['rdates']).each do |rdate|
        next if rdate.blank?
        parsed_date = Date.parse(rdate.to_s) rescue nil
        next unless parsed_date

        exact_datetime = base_time.change(year: parsed_date.year, month: parsed_date.month, day: parsed_date.day)
        s.add_recurrence_time(exact_datetime)
      end

      s
    end

    def upcoming_occurrences(limit = 5, from_time = Time.current)
      schedule.next_occurrences(limit, from_time.in_time_zone(event_time_zone))
    end

    def upcoming_occurrences_in_zone(limit = 5, from_time = Time.current, zone_type = :event)
      target_zone = resolve_zone_type(zone_type)
      schedule.next_occurrences(limit, from_time.in_time_zone(target_zone))
    end

    def first_occurrence
      schedule.first    
    end

    def rule
      schedule.recurrence_rules.first
    end

    delegate :formatted_start_time, :formatted_end_time, :formatted_duration, :formatted_upcoming_occurrences, to: :summary

    # Human-readable recurrence summary. Deliberately NOT delegated as #to_s:
    # overriding #to_s on the host model breaks interpolation, logging, etc.
    def recurrence_summary(options = {})
      summary(options).to_s
    end

    private

    # --- Приватные методы безопасности (Safe Attributes) ---

    def recurrence_attribute_present?(field_name)
      return false if field_name.blank?
      respond_to?(field_name) && (respond_to?(:has_attribute?) ? has_attribute?(field_name) : true)
    end

    def safe_read_attribute(field_name)
      return nil unless recurrence_attribute_present?(field_name)
      has_attribute?(field_name) ? read_attribute(field_name) : public_send(field_name)
    rescue StandardError
      nil
    end

    def safe_write_attribute(field_name, value)
      return false unless recurrence_attribute_present?(field_name)

      if respond_to?(:write_attribute) && has_attribute?(field_name)
        write_attribute(field_name, value) if read_attribute(field_name) != value
      elsif respond_to?("#{field_name}=")
        public_send("#{field_name}=", value)
      end
      rescue StandardError => e
      Rails.logger.warn("[RecurrenceUi] Could not write to attribute #{field_name}: #{e.message}")
      false
    end

    def time_in_zone(time, zone_type = :event)
      return nil unless time
      target_zone = resolve_zone_type(zone_type)
      time.in_time_zone(target_zone)
    end

    def process_recurrence_time_attributes
      duration_fields_submitted = [form_duration_days, form_duration_hours, form_duration_minutes].any?(&:present?)
      form_submitted = form_start_date.present? || form_duration_mode.present? ||
                       duration_fields_submitted || form_end_date.present?

      # Not submitted through the recurrence form (API, console, other forms):
      # leave stored start/end/duration untouched instead of overwriting them
      # with defaults on every save.
      return unless form_submitted

      tz = event_time_zone

      if form_start_date.present?
        time_str = form_start_time.presence || RecurrenceUi.config.resolved_start_time
        parsed_start = parse_recurrence_time(tz, form_start_date, time_str)
        safe_write_attribute(self.class.recurrence_start_time_field, parsed_start) if parsed_start
      end

      start_val = recurrence_start_time
      return unless start_val.present?

      dur_field = self.class.recurrence_duration_field
      end_field = self.class.recurrence_end_time_field

      if form_duration_mode == 'end_at'
        if form_end_date.present?
          end_time_str = form_end_time.presence || RecurrenceUi.config.resolved_end_time
          parsed_end = parse_recurrence_time(tz, form_end_date, end_time_str)

          if parsed_end.present?
            safe_write_attribute(end_field, parsed_end)
            safe_write_attribute(dur_field, (parsed_end - start_val).to_i)
          end
        end
      elsif form_duration_mode == 'duration' || duration_fields_submitted
        days    = form_duration_days.to_i
        hours   = form_duration_hours.to_i
        minutes = form_duration_minutes.to_i
        total_seconds = (days * 1.day + hours * 1.hour + minutes * 1.minute).to_i

        safe_write_attribute(dur_field, total_seconds)
        safe_write_attribute(end_field, start_val + total_seconds.seconds)
      end

      if form_duration_mode.present?
        current_rules = recurrence_raw_rules.deep_dup
        current_rules[:form_duration_mode] = form_duration_mode
        public_send("#{self.class.recurrence_rules_field}=", current_rules)
      end
    end

    def parse_recurrence_time(time_zone, date, time)
      # Parse the date strictly first: TimeZone#parse is lenient and would
      # happily turn garbage like "not-a-date 09:00" into some time.
      parsed_date = Date.parse(date.to_s)
      time_zone.parse("#{parsed_date.iso8601} #{time}")
    rescue ArgumentError, TypeError
      nil
    end

    # Validates the stored rules payload and the recurrence form fields so
    # malformed JSON / unparseable rules fail with errors on the record
    # instead of being silently dropped (see #schedule, which only logs
    # because it also runs for already-persisted data).
    def validate_recurrence_rules
      field = self.class.recurrence_rules_field
      data = recurrence_rules_data_for_validation

      if @recurrence_rules_parse_error || data == :invalid
        errors.add(field, "is invalid")
        return
      end
      if data.blank?
        validate_recurrence_time_ranges(field)
        return
      end

      unless data.is_a?(Hash)
        errors.add(field, "is invalid")
        return
      end

      data = data.with_indifferent_access
      rules = data[:rrules] || (data[:rule_type] ? [data] : [])

      unless rules.is_a?(Array)
        errors.add(field, "is invalid")
        return
      end

      rules.each do |rule_hash|
        next if rule_hash.blank?

        unless rule_hash.is_a?(Hash)
          errors.add(field, "is invalid")
          break
        end

        begin
          normalized = rule_hash.deep_stringify_keys.deep_dup
          if normalized['rule_type'] == 'IceCube::MonthlyRule' &&
             normalized.dig('validations', 'day_of_week').is_a?(Hash)
            normalized['validations']['day_of_week'] = normalized['validations']['day_of_week'].transform_values do |days|
              Array(days).map { |day| day.to_i == 0 ? 7 : day.to_i }
            end
          end
          IceCube::Rule.from_hash(normalized)
        rescue StandardError
          errors.add(field, "is invalid")
          break
        end
      end

      %i[exdates rdates].each do |key|
        Array(data[key]).each do |value|
          next if value.blank?

          begin
            Date.parse(value.to_s)
          rescue ArgumentError, TypeError
            errors.add(field, "is invalid")
            break
          end
        end
      end

      validate_recurrence_time_ranges(field)
    end

    def recurrence_rules_data_for_validation
      raw = safe_read_attribute(self.class.recurrence_rules_field)
      return raw if raw.blank? || raw.is_a?(Hash)

      if raw.is_a?(String)
        begin
          JSON.parse(raw)
        rescue JSON::ParserError
          :invalid
        end
      else
        :invalid
      end
    end

    def validate_recurrence_time_ranges(rules_field)
      tz = event_time_zone

      if form_start_date.present?
        time_str = form_start_time.presence || RecurrenceUi.config.resolved_start_time
        if parse_recurrence_time(tz, form_start_date, time_str).nil?
          errors.add(self.class.recurrence_start_time_field || :form_start_date, "is invalid")
        end
      end

      if form_duration_mode == 'end_at' && form_end_date.present?
        end_time_str = form_end_time.presence || RecurrenceUi.config.resolved_end_time
        parsed_end = parse_recurrence_time(tz, form_end_date, end_time_str)
        if parsed_end.nil?
          errors.add(self.class.recurrence_end_time_field || :form_end_date, "is invalid")
        else
          effective_start = if form_start_date.present?
                              parse_recurrence_time(tz, form_start_date, form_start_time.presence || RecurrenceUi.config.resolved_start_time)
                            else
                              recurrence_start_time
                            end
          if effective_start.present? && parsed_end < effective_start
            errors.add(self.class.recurrence_end_time_field || :form_end_date, "must be after the start time")
          end
        end
      end

      duration = current_duration_seconds
      if duration.present? && duration.negative? && self.class.recurrence_duration_field.present?
        errors.add(self.class.recurrence_duration_field, "must be greater than or equal to 0")
      end

      start_time = recurrence_start_time
      end_time = recurrence_end_time
      form_end_submitted = form_duration_mode == 'end_at' && form_end_date.present?
      if start_time.present? && end_time.present? && end_time < start_time && !form_end_submitted &&
         self.class.recurrence_end_time_field.present?
        errors.add(self.class.recurrence_end_time_field, "must be after the start time")
      end
    rescue StandardError
      errors.add(rules_field, "is invalid")
    end

    def resolve_zone_type(zone_type)
      zone_type = :application if event_time_zone.nil?
      case zone_type
      when :event
        event_time_zone
      when :application, :app
        Time.zone
      else
        Time.find_zone(zone_type) || Time.zone
      end
    end
  end
end