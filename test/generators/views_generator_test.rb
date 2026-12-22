require "test_helper"
require "rails/generators"
require "rails/generators/actions"
require_relative "../../lib/generators/recurrence_ui/views_generator"
require "tmpdir"

class ViewsGeneratorTest < ActiveSupport::TestCase
  test "source root contains the component template and partials" do
    root = RecurrenceUi::Generators::ViewsGenerator.source_root
    assert File.file?(File.join(root, "app/components/recurrence_ui/recurrence_picker_component.html.erb")),
           "expected recurrence_picker_component.html.erb under #{root}"
    assert Dir.glob(File.join(root, "app/views/recurrence_ui/_*.html.erb")).size > 10
  end

  test "generator copies the component template and all partials into the destination" do
    Dir.mktmpdir do |dir|
      generator = RecurrenceUi::Generators::ViewsGenerator.new([], {}, destination_root: dir)
      generator.invoke_all

      assert File.file?(File.join(dir, "app/components/recurrence_ui/recurrence_picker_component.html.erb"))
      copied = Dir.glob(File.join(dir, "app/views/recurrence_ui/_*.html.erb"))
      source = Dir.glob(File.join(RecurrenceUi::Generators::ViewsGenerator.source_root,
                                   "app/views/recurrence_ui/_*.html.erb"))
      assert_equal source.size, copied.size
      assert copied.any? { |path| path.end_with?("_rule_card.html.erb") }
    end
  end
end
