class CreateTickets < ActiveRecord::Migration[8.1]
  def change
    create_table :tickets do |t|
      t.string :number, null: false
      t.references :branch, null: false, foreign_key: true
      t.references :customer, null: false, foreign_key: true
      t.string :status, default: 'waiting'
      t.boolean :is_priority, default: false
      t.string :priority_reason
      t.datetime :called_at
      t.datetime :served_at
      t.datetime :completed_at

      t.timestamps
    end

    add_index :tickets, :number
    add_index :tickets, :status
    add_index :tickets, [:branch_id, :status, :created_at]
  end
end
