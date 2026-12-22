class CreateEvents < ActiveRecord::Migration[7.1]
  def change
    create_table :events do |t|
      t.string :title
      t.json :recurrence_raw_rules, default: {}, null: false
      t.datetime :start_at
      t.datetime :end_at
      t.integer :duration
      t.string :time_zone

      t.timestamps
    end
  end
end
