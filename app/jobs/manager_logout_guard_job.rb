# frozen_string_literal: true

# Ensures no active session remains when manager logs out
# Detects orphaned sessions and cleans them up
# Scheduled to run every 1 minute via Solid Queue recurring tasks
class ManagerLogoutGuardJob < ApplicationJob
  queue_as :critical

  # Retry configuration
  retry_on StandardError, wait: 1.minute, attempts: 3

  # Sessions idle for more than 4 hours are considered orphaned
  SESSION_TIMEOUT_HOURS = 4

  def perform
    check_orphaned_sessions
    check_stuck_sessions
    check_sessions_with_active_service
  end

  private

  def check_orphaned_sessions
    # Find sessions that have been active/paused for too long without activity
    orphaned = ManagerSession.where(status: %w[active paused])
                             .where('started_at < ?', SESSION_TIMEOUT_HOURS.hours.ago)
                             .where(ended_at: nil)

    orphaned.find_each do |session|
      Rails.logger.warn "[ManagerLogoutGuardJob] Found orphaned session: " \
                        "#{session.id} (manager: #{session.manager.email})"

      session.force_end!(reason: 'Session timeout - no activity for 4 hours')

      # Notify manager via WebSocket
      ActionCable.server.broadcast(
        "manager_#{session.manager_id}",
        {
          type: 'session_timeout',
          message: 'Ваша сессия завершена из-за длительного отсутствия активности'
        }
      )
    end
  end

  def check_stuck_sessions
    # Find sessions where manager has been serving for too long (> 3 hours)
    stuck_sessions = ManagerSession.joins(manager: :ticket_services)
                                   .where(manager_sessions: { status: 'active' })
                                   .where(ticket_services: { status: 'in_progress' })
                                   .where('ticket_services.started_at < ?', 3.hours.ago)
                                   .distinct

    stuck_sessions.each do |session|
      Rails.logger.warn "[ManagerLogoutGuardJob] Found stuck session with long service: " \
                        "#{session.id} (manager: #{session.manager.email})"

      # Auto-close the ticket that's being served
      ticket_service = session.manager.current_ticket_service
      if ticket_service
        ticket = ticket_service.ticket
        ticket.auto_close! if ticket.may_auto_close?

        Rails.logger.info "[ManagerLogoutGuardJob] Auto-closed stuck ticket " \
                          "#{ticket.number} in session #{session.id}"
      end
    end
  end

  def check_sessions_with_active_service
    # Ensure sessions marked as offline don't have active services
    offline_with_active = ManagerSession.status_offline
                                        .joins(manager: :ticket_services)
                                        .where(ticket_services: { status: 'in_progress' })
                                        .distinct

    offline_with_active.each do |session|
      Rails.logger.error "[ManagerLogoutGuardJob] Session #{session.id} is offline " \
                         "but has active services!"

      # Force complete the active services
      session.manager.ticket_services.status_in_progress.each do |ts|
        ts.update!(
          status: 'completed',
          result: 'system_closed',
          completed_at: Time.current
        )

        ts.ticket.auto_close! if ts.ticket.may_auto_close?
      end
    end
  end
end
