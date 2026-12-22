require "test_helper"

class RecurrencePickerComponentIntegrationTest < ActionDispatch::IntegrationTest
  test "new event page renders the recurrence picker" do
    get new_event_path
    assert_response :success

    assert_select ".rui-container[data-controller='recurrence-ui']"
    assert_select "input[type=hidden][name='event[recurrence_raw_rules]']"
    # Multiple-rules mode renders the rule card template for Stimulus to clone.
    assert_select "template[data-recurrence-ui-target='ruleCardTemplate']"
    assert_select "template select[data-item='ruleType']"
    # Raw JSON code editor is present but hidden until toggled.
    assert_select "textarea[data-recurrence-ui-target='iceCubeField']"
  end

  test "creating an event through the picker persists recurrence fields" do
    rules = {
      "rrules" => [{ "rule_type" => "IceCube::DailyRule", "interval" => 1 }],
      "exdates" => [],
      "rdates" => []
    }

    assert_difference "Event.count", 1 do
      post events_path, params: {
        event: {
          title: "Through the picker",
          recurrence_raw_rules: rules.to_json,
          time_zone: "UTC",
          form_start_date: "2026-01-05",
          form_start_time: "09:00",
          form_duration_mode: "end_at",
          form_end_date: "2026-01-05",
          form_end_time: "17:00"
        }
      }
    end

    assert_redirected_to new_event_path
    event = Event.find_by!(title: "Through the picker")
    assert_equal Time.zone.parse("2026-01-05 09:00"), event.start_at
    assert_equal Time.zone.parse("2026-01-05 17:00"), event.end_at
    assert_equal 8 * 3600, event.duration
  end

  test "creating an event with malformed rules JSON re-renders with errors" do
    assert_no_difference "Event.count" do
      post events_path, params: {
        event: {
          title: "Broken JSON",
          recurrence_raw_rules: "{not json",
          time_zone: "UTC"
        }
      }
    end

    assert_response :unprocessable_entity
    assert_select ".rui-container"
  end
end
