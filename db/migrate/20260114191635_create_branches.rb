class CreateBranches < ActiveRecord::Migration[8.1]
  def change
    create_table :branches do |t|
      t.string :name, null: false
      t.string :code, null: false
      t.string :address
      t.boolean :is_premium, default: false
      t.boolean :active, default: true

      t.timestamps
    end

    add_index :branches, :code, unique: true
    add_index :branches, :active
  end
end
