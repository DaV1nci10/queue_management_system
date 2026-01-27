class CreateManagers < ActiveRecord::Migration[8.1]
  def change
    create_table :managers do |t|
      t.string :name, null: false
      t.string :email, null: false
      t.string :role
      t.references :branch, null: false, foreign_key: true
      t.boolean :active, default: true

      t.timestamps
    end

    add_index :managers, :email, unique: true
    add_index :managers, :active
  end
end
