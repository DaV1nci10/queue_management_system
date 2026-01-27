# frozen_string_literal: true

# Auto-closes tickets that have been in 'serving' status for more than 3 hours
# Scheduled to run every 15 minutes via Solid Queue recurring tasks
class AutoCloseStuckTicketsJob < ApplicationJob
  queue_as :critical

  # Retry configuration
  retry_on StandardError, wait: :exponentially_longer, attempts: 5

  def perform
    # Eager load ticket_services to prevent N+1 queries when closing services
    stuck_tickets = Ticket.includes(:ticket_services).stuck

    Rails.logger.info "[AutoCloseStuckTicketsJob] Found #{stuck_tickets.count} stuck tickets"

    stuck_tickets.find_each do |ticket|
      begin
        close_stuck_ticket(ticket)
      rescue StandardError => e
        Rails.logger.error "[AutoCloseStuckTicketsJob] Error closing ticket #{ticket.id}: #{e.message}"
        # Continue processing other tickets
      end
    end

    Rails.logger.info "[AutoCloseStuckTicketsJob] Completed processing stuck tickets"
  end

  private

  def close_stuck_ticket(ticket)
    return unless ticket.may_auto_close?

    ticket.auto_close!

    # Close all in-progress services (no N+1: ticket_services already eager loaded)
    ticket.ticket_services.select { |ts| ts.status == 'in_progress' }.each do |service|
      service.update!(
        status: 'completed',
        result: 'system_closed',
        completed_at: Time.current
      )
    end

    Rails.logger.info "[AutoCloseStuckTicketsJob] Auto-closed ticket #{ticket.number} " \
                      "(served_at: #{ticket.served_at}, duration: #{duration_in_hours(ticket)} hours)"

    # Broadcast to client
    ActionCable.server.broadcast(
      "ticket_#{ticket.id}",
      {
        type: 'auto_closed',
        message: I18n.t('tickets.auto_closed')
      }
    )
  end

  def duration_in_hours(ticket)
    return 0 unless ticket.served_at

    ((Time.current - ticket.served_at) / 3600).round(2)
  end
end
