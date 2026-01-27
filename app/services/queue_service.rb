# frozen_string_literal: true

# QueueService handles queue operations with optimized eager loading to prevent N+1 queries
# This service demonstrates best practices for loading associations efficiently
#
# Usage:
#   QueueService.new(branch).waiting_tickets
#   QueueService.new(branch).call_next_ticket(manager)
#   QueueService.new(branch).queue_stats
#
class QueueService
  attr_reader :branch

  def initialize(branch)
    @branch = branch
  end

  # Get all waiting tickets with eager loaded associations for display
  # Prevents N+1 queries when accessing customer, services in views
  #
  # Returns: ActiveRecord::Relation with eager loaded associations
  def waiting_tickets
    branch.tickets
          .includes(:customer, :services, ticket_services: :manager)
          .waiting
          .by_priority
  end

  # Get active tickets (waiting, called, serving) with associations
  def active_tickets
    branch.tickets
          .includes(:customer, :services, ticket_services: :manager)
          .active
          .by_priority
  end

  # Get tickets for today with minimal associations for analytics
  def todays_tickets
    branch.tickets
          .includes(:customer, ticket_services: :service)
          .today
          .order(created_at: :desc)
  end

  # Call next ticket in queue with eager loading for display
  # Returns: Ticket object or nil if no tickets waiting
  def call_next_ticket(manager)
    # Eager load for immediate display after calling
    ticket = branch.tickets
                   .includes(:customer, ticket_services: :service)
                   .waiting
                   .by_priority
                   .first

    return nil unless ticket

    ActiveRecord::Base.transaction do
      ticket.call!

      # Start first service if available
      ticket_service = ticket.current_service
      ticket_service&.start!(manager)

      # Broadcast queue update via Action Cable
      broadcast_queue_update(ticket)
    end

    ticket
  end

  # Get queue statistics without N+1 queries
  # Uses database aggregations instead of loading records
  #
  # Returns: Hash with queue metrics
  def queue_stats
    tickets_scope = branch.tickets.today

    {
      waiting_count: tickets_scope.waiting.count,
      active_count: tickets_scope.active.count,
      completed_count: tickets_scope.where(status: 'completed').count,
      cancelled_count: tickets_scope.where(status: 'cancelled').count,
      priority_count: tickets_scope.where(is_priority: true).count,
      avg_wait_time_minutes: calculate_avg_wait_time(tickets_scope),
      longest_wait_minutes: calculate_longest_wait(tickets_scope)
    }
  end

  # Get manager performance stats with eager loading
  def manager_stats(manager)
    # Eager load tickets for performance calculations
    ticket_services = manager.ticket_services
                             .includes(ticket: :customer)
                             .where(tickets: { branch_id: branch.id, created_at: Time.current.all_day })

    completed = ticket_services.where(status: 'completed')

    {
      tickets_served: completed.count,
      currently_serving: manager.serving?,
      avg_service_time: completed.average('CAST((julianday(completed_at) - julianday(started_at)) * 1440 AS INTEGER)'),
      total_service_time: completed.sum('CAST((julianday(completed_at) - julianday(started_at)) * 1440 AS INTEGER)')
    }
  end

  # Find ticket by number with all associations for display
  def find_ticket_by_number(ticket_number)
    branch.tickets
          .includes(:customer, :services, :branch, ticket_services: [:service, :manager])
          .find_by(number: ticket_number)
  end

  # Get tickets by customer with associations
  def customer_tickets(customer, limit: 10)
    customer.tickets
            .includes(:branch, :services, ticket_services: :manager)
            .where(branch: branch)
            .order(created_at: :desc)
            .limit(limit)
  end

  # Get tickets by status with associations
  def tickets_by_status(status)
    branch.tickets
          .includes(:customer, :services)
          .where(status: status)
          .order(created_at: :desc)
  end

  # Get priority tickets queue
  def priority_queue
    branch.tickets
          .includes(:customer, :services)
          .where(status: 'waiting', is_priority: true)
          .order(created_at: :asc)
  end

  # Get regular tickets queue
  def regular_queue
    branch.tickets
          .includes(:customer, :services)
          .where(status: 'waiting', is_priority: false)
          .order(created_at: :asc)
  end

  # Bulk update tickets status (for admin operations)
  def bulk_cancel_tickets(ticket_ids)
    tickets = branch.tickets
                    .includes(:ticket_services)
                    .where(id: ticket_ids, status: %w[waiting called])

    ActiveRecord::Base.transaction do
      tickets.find_each do |ticket|
        ticket.cancel!
        broadcast_queue_update(ticket)
      end
    end

    tickets.count
  end

  private

  # Calculate average wait time using database aggregation
  def calculate_avg_wait_time(tickets_scope)
    tickets_scope.where.not(called_at: nil)
                 .average('CAST((julianday(called_at) - julianday(created_at)) * 1440 AS INTEGER)')
                 &.round(2) || 0
  end

  # Calculate longest current wait time
  def calculate_longest_wait(tickets_scope)
    oldest_ticket = tickets_scope.waiting.order(created_at: :asc).first
    return 0 unless oldest_ticket

    ((Time.current - oldest_ticket.created_at) / 60).round
  end

  # Broadcast queue update via Action Cable
  def broadcast_queue_update(ticket)
    ActionCable.server.broadcast(
      "queue_#{branch.id}",
      {
        type: 'queue_update',
        ticket_id: ticket.id,
        status: ticket.status
      }
    )
  end
end
