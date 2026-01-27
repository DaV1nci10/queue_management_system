class CreateCustomers < ActiveRecord::Migration[8.1]
  def change
    create_table :customers do |t|
      t.string :iin, null: false
      t.string :name
      t.string :phone
      t.string :segment
      t.string :crm_id

      t.timestamps
    end

    add_index :customers, :iin, unique: true
    add_index :customers, :crm_id
  end
end
