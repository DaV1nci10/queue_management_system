# frozen_string_literal: true

# RedirectService handles ticket redirection operations with optimized queries
# Demonstrates eager loading for complex multi-step operations
#
# Usage:
#   RedirectService.new(ticket_service).redirect_to_service(new_service, reason)
#   RedirectService.new(ticket_service).redirect_to_manager(new_manager, reason)
#
class RedirectService
  attr_reader :ticket_service

  def initialize(ticket_service)
    # Eager load associations needed for redirect operations
    @ticket_service = TicketService.includes(
      :service,
      :manager,
      ticket: [:customer, :branch, :services]
    ).find(ticket_service.id)
  end

  # Redirect current service to a different service
  # Validates segment compatibility and creates new ticket_service
  #
  # Returns: [success: Boolean, new_ticket_service: TicketService, errors: Array]
  def redirect_to_service(new_service, reason:, redirected_by:)
    validate_redirect_eligibility!
    validate_service_segment_compatibility!(new_service)

    result = nil

    ActiveRecord::Base.transaction do
      # Mark current service as redirected
      ticket_service.update!(
        status: 'redirected',
        result: 'redirected',
        completed_at: Time.current,
        redirect_reason: reason
      )

      # Create new ticket service for redirected service
      result = ticket_service.ticket.ticket_services.create!(
        service: new_service,
        status: 'pending',
        position: ticket_service.ticket.ticket_services.maximum(:position).to_i + 1,
        redirected_from_id: ticket_service.id,
        redirect_reason: reason
      )

      # Log redirect
      log_redirect(new_service, reason, redirected_by)

      # Broadcast update
      broadcast_redirect(result)
    end

    { success: true, new_ticket_service: result, errors: [] }
  rescue RedirectValidationError => e
    { success: false, new_ticket_service: nil, errors: [e.message] }
  end

  # Redirect to different manager (same service)
  def redirect_to_manager(new_manager, reason:)
    validate_redirect_eligibility!
    validate_manager_availability!(new_manager)
    validate_manager_service_capability!(new_manager)

    ActiveRecord::Base.transaction do
      # Update current ticket service with new manager
      ticket_service.update!(
        status: 'pending',
        manager: nil, # Clear current manager
        redirect_reason: reason,
        redirected_from_manager_id: ticket_service.manager_id
      )

      # Log redirect
      log_manager_redirect(new_manager, reason)

      # Broadcast to new manager queue
      broadcast_manager_redirect(new_manager)
    end

    { success: true, errors: [] }
  rescue RedirectValidationError => e
    { success: false, errors: [e.message] }
  end

  # Get redirect history for ticket with eager loading
  def redirect_history
    ticket_service.ticket
                  .ticket_services
                  .includes(:service, :manager)
                  .where(status: 'redirected')
                  .order(created_at: :asc)
  end

  # Get redirect statistics for branch
  def self.branch_redirect_stats(branch, date_range: Time.current.all_day)
    # Use eager loading for report generation
    ticket_services = TicketService.includes(ticket: :branch, service: nil, manager: nil)
                                   .where(tickets: { branch_id: branch.id })
                                   .where(status: 'redirected')
                                   .where(created_at: date_range)

    {
      total_redirects: ticket_services.count,
      redirects_by_service: ticket_services.joins(:service)
                                          .group('services.name')
                                          .count,
      redirects_by_reason: ticket_services.group(:redirect_reason)
                                         .count,
      avg_redirects_per_ticket: calculate_avg_redirects(branch, date_range)
    }
  end

  # Find tickets with multiple redirects (potential issues)
  def self.problematic_tickets(branch, min_redirects: 2)
    # Eager load for analysis
    tickets = Ticket.includes(:customer, :services, ticket_services: [:service, :manager])
                    .where(branch: branch)
                    .where(status: %w[waiting called serving])
                    .select do |ticket|
                      ticket.ticket_services.where(status: 'redirected').count >= min_redirects
                    end

    tickets
  end

  private

  def validate_redirect_eligibility!
    raise RedirectValidationError, 'Ticket service must be in progress' unless ticket_service.in_progress?
    raise RedirectValidationError, 'Ticket must be in serving status' unless ticket_service.ticket.serving?
  end

  def validate_service_segment_compatibility!(new_service)
    ticket = ticket_service.ticket
    customer = ticket.customer

    # Prevent FL <-> UL redirects (business rule)
    current_segment = ticket_service.service.segment
    new_segment = new_service.segment

    incompatible = (current_segment == 'individual' && new_segment == 'legal_entity') ||
                   (current_segment == 'legal_entity' && new_segment == 'individual')

    if incompatible
      raise RedirectValidationError,
            'Запрещено перенаправление между ФЛ и ЮЛ сегментами'
    end

    # Validate customer segment matches service
    unless customer_segment_matches_service?(customer, new_service)
      raise RedirectValidationError,
            "Сегмент клиента (#{customer.segment}) не соответствует услуге (#{new_service.segment})"
    end
  end

  def validate_manager_availability!(new_manager)
    raise RedirectValidationError, 'Manager is not active' unless new_manager.active?

    if new_manager.serving?
      raise RedirectValidationError, 'Manager is currently serving another customer'
    end
  end

  def validate_manager_service_capability!(new_manager)
    # No N+1: manager.services already eager loaded if using proper scope
    unless new_manager.services.include?(ticket_service.service)
      raise RedirectValidationError,
            "Менеджер не может обслуживать услугу: #{ticket_service.service.name}"
    end
  end

  def customer_segment_matches_service?(customer, service)
    return true if service.segment == 'all' # Universal service

    customer.segment == service.segment || customer.segment == 'premier'
  end

  def log_redirect(new_service, reason, redirected_by)
    Rails.logger.info "[RedirectService] Ticket #{ticket_service.ticket.number} " \
                      "redirected from #{ticket_service.service.name} to #{new_service.name}. " \
                      "Reason: #{reason}, By: #{redirected_by}"
  end

  def log_manager_redirect(new_manager, reason)
    Rails.logger.info "[RedirectService] Ticket #{ticket_service.ticket.number} " \
                      "reassigned to manager #{new_manager.name}. " \
                      "Reason: #{reason}"
  end

  def broadcast_redirect(new_ticket_service)
    ActionCable.server.broadcast(
      "queue_#{ticket_service.ticket.branch_id}",
      {
        type: 'service_redirected',
        ticket_id: ticket_service.ticket_id,
        old_service_id: ticket_service.service_id,
        new_service_id: new_ticket_service.service_id
      }
    )
  end

  def broadcast_manager_redirect(new_manager)
    ActionCable.server.broadcast(
      "manager_queue_#{new_manager.branch_id}",
      {
        type: 'ticket_reassigned',
        ticket_id: ticket_service.ticket_id,
        manager_id: new_manager.id
      }
    )
  end

  def self.calculate_avg_redirects(branch, date_range)
    tickets = Ticket.includes(:ticket_services)
                    .where(branch: branch, created_at: date_range)

    total_redirects = tickets.sum { |t| t.ticket_services.where(status: 'redirected').count }
    tickets_with_redirects = tickets.count { |t| t.ticket_services.where(status: 'redirected').any? }

    return 0 if tickets_with_redirects.zero?

    (total_redirects.to_f / tickets_with_redirects).round(2)
  end
end

# Custom error for redirect validation failures
class RedirectValidationError < StandardError; end
