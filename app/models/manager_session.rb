# frozen_string_literal: true

class ManagerSession < ApplicationRecord
  # === Associations ===
  belongs_to :manager
  belongs_to :branch  # Can differ from manager.branch_id (rotation support)

  # === Enums ===
  enum :status, {
    active: 'active',
    paused: 'paused',
    offline: 'offline'
  }, prefix: true

  # === Validations ===
  validates :window_number, presence: true
  validates :branch_id, presence: true

  validate :no_window_conflict, on: :create

  # === Scopes ===
  scope :current, -> { where(status: %w[active paused]).order(started_at: :desc) }
  scope :active_sessions, -> { status_active }

  # === Callbacks ===
  before_create :set_started_at
  after_update :broadcast_status_change, if: :saved_change_to_status?

  # === Instance Methods ===

  # Pause the session (e.g., lunch break)
  def pause!
    raise ActiveServiceError, 'Cannot pause while serving a customer' if manager_serving?

    update!(status: :paused, paused_at: Time.current)
    Rails.logger.info "Manager #{manager.email} paused session at window #{window_number}"
  end

  # Resume from pause
  def resume!
    raise InvalidStateError, 'Session is not paused' unless status_paused?

    update!(status: :active, resumed_at: Time.current)
    Rails.logger.info "Manager #{manager.email} resumed session at window #{window_number}"
  end

  # End the session (logout)
  def end!
    # CRITICAL: Prevent logout during active service
    if manager_serving?
      raise ActiveServiceError,
            'Невозможно завершить сеанс пока вы обслуживаете клиента. ' \
            'Пожалуйста, завершите обслуживание текущего клиента перед выходом.'
    end

    update!(status: :offline, ended_at: Time.current)
    Rails.logger.info "Manager #{manager.email} ended session at window #{window_number}"
  end

  # Force end (admin only)
  def force_end!(reason: nil)
    update!(
      status: :offline,
      ended_at: Time.current,
      force_ended: true,
      force_end_reason: reason
    )
    Rails.logger.warn "Manager session force ended: #{manager.email}, reason: #{reason}"
  end

  # Calculate active duration in minutes
  def active_duration_minutes
    return 0 unless started_at

    end_time = ended_at || Time.current
    total = end_time - started_at

    # Subtract pause time
    total -= pause_duration_seconds if pause_duration_seconds

    (total / 60).round
  end

  # Calculate pause duration in seconds
  def pause_duration_seconds
    return 0 unless paused_at

    resume_time = resumed_at || (status_paused? ? Time.current : paused_at)
    resume_time - paused_at
  end

  # Check if manager is currently serving a customer
  def manager_serving?
    manager.current_ticket_service.present?
  end

  # Get tickets served during this session
  def tickets_served
    return Ticket.none unless started_at

    end_time = ended_at || Time.current

    manager.ticket_services
           .joins(:ticket)
           .where(ticket_services: { started_at: started_at..end_time })
           .distinct
           .count
  end

  private

  def set_started_at
    self.started_at ||= Time.current
  end

  def no_window_conflict
    # Check if another manager is using the same window in this branch
    conflict = ManagerSession.where(
      branch_id: branch_id,
      window_number: window_number,
      status: %w[active paused]
    ).where.not(id: id).exists?

    if conflict
      errors.add(:window_number, "Окно #{window_number} уже занято другим менеджером")
    end
  end

  def broadcast_status_change
    ActionCable.server.broadcast(
      "branch_#{branch_id}_managers",
      {
        type: 'manager_status_change',
        manager_id: manager_id,
        window_number: window_number,
        status: status
      }
    )
  end
end

# Custom Errors
class ActiveServiceError < StandardError; end
class InvalidStateError < StandardError; end
