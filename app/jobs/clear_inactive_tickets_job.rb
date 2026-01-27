# frozen_string_literal: true

# Cleans up old or inactive queue tickets from database
# Scheduled to run every 10 minutes via Solid Queue recurring tasks
class ClearInactiveTicketsJob < ApplicationJob
  queue_as :default

  # Retry configuration
  retry_on StandardError, wait: :exponentially_longer, attempts: 5

  # Clear tickets older than 30 days
  RETENTION_DAYS = 30

  def perform
    cutoff_date = RETENTION_DAYS.days.ago

    # Delete old completed tickets (keeping last 7 days for analytics)
    old_completed = Ticket.where(status: 'completed')
                          .where('completed_at < ?', cutoff_date)

    deleted_count = old_completed.count

    Rails.logger.info "[ClearInactiveTicketsJob] Deleting #{deleted_count} old completed tickets"

    old_completed.delete_all

    # Clean up orphaned ticket services (safety check)
    orphaned_services = TicketService.left_joins(:ticket).where(tickets: { id: nil })
    orphaned_count = orphaned_services.count

    if orphaned_count > 0
      Rails.logger.warn "[ClearInactiveTicketsJob] Found #{orphaned_count} orphaned ticket services"
      orphaned_services.delete_all
    end

    # Cancel abandoned tickets (waiting for more than 24 hours)
    abandoned = Ticket.where(status: 'waiting')
                      .where('created_at < ?', 24.hours.ago)

    abandoned.find_each do |ticket|
      ticket.cancel! if ticket.may_cancel?
      Rails.logger.info "[ClearInactiveTicketsJob] Cancelled abandoned ticket #{ticket.number}"
    end

    Rails.logger.info "[ClearInactiveTicketsJob] Cleanup complete: " \
                      "deleted #{deleted_count} tickets, " \
                      "#{orphaned_count} orphaned services, " \
                      "#{abandoned.count} abandoned tickets"
  end
end
