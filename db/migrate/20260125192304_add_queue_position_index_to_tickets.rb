class AddQueuePositionIndexToTickets < ActiveRecord::Migration[8.1]
  def change
    # Composite index optimized for position_in_queue query
    # Covers: branch_id, status='waiting', is_priority DESC, created_at ASC
    # This allows the database to efficiently find all waiting tickets ahead in queue
    add_index :tickets, [:branch_id, :status, :is_priority, :created_at],
              name: 'index_tickets_on_queue_position',
              where: "status = 'waiting'"
  end
end
