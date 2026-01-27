class CreateServices < ActiveRecord::Migration[8.1]
  def change
    create_table :services do |t|
      t.string :name, null: false
      t.string :code, null: false
      t.string :segment
      t.integer :estimated_duration_minutes, default: 15
      t.boolean :active, default: true

      t.timestamps
    end

    add_index :services, :code, unique: true
    add_index :services, :segment
    add_index :services, :active
  end
end
