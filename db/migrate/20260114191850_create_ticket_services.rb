class CreateTicketServices < ActiveRecord::Migration[8.1]
  def change
    create_table :ticket_services do |t|
      t.references :ticket, null: false, foreign_key: true
      t.references :service, null: false, foreign_key: true
      t.references :manager, foreign_key: true
      t.integer :position, default: 1
      t.string :status, default: 'pending'
      t.datetime :started_at
      t.datetime :completed_at
      t.string :result

      t.timestamps
    end

    add_index :ticket_services, [:ticket_id, :position]
    add_index :ticket_services, :status
  end
end
