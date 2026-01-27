# frozen_string_literal: true

class AddUuidToTickets < ActiveRecord::Migration[8.1]
  def change
    # Add UUID column for globally unique ticket identification
    add_column :tickets, :uuid, :string, null: false, default: -> { 'gen_random_uuid()' }

    # Add composite unique index for ticket number scoped to branch and date
    # This allows ticket numbers to reset daily while preventing duplicates within the same day
    add_index :tickets, [:branch_id, :number, 'DATE(created_at)'],
              unique: true,
              name: 'index_tickets_on_branch_number_date',
              using: :btree

    # Add index on UUID for fast lookups
    add_index :tickets, :uuid, unique: true

    # Backfill UUIDs for existing tickets (if any)
    reversible do |dir|
      dir.up do
        # For SQLite, we use a simple counter-based approach since gen_random_uuid() is not available
        execute <<-SQL
          CREATE TRIGGER tickets_uuid_default
          AFTER INSERT ON tickets
          FOR EACH ROW
          WHEN NEW.uuid IS NULL
          BEGIN
            UPDATE tickets SET uuid = (
              SELECT lower(hex(randomblob(16)))
            ) WHERE id = NEW.id;
          END;
        SQL
      end

      dir.down do
        execute 'DROP TRIGGER IF EXISTS tickets_uuid_default;'
      end
    end
  end
end
