class TicketService < ApplicationRecord
  belongs_to :ticket
  belongs_to :service
  belongs_to :manager, optional: true

  # Status enum
  STATUSES = %w[pending in_progress completed redirected].freeze
  RESULTS = %w[success failure redirected].freeze

  scope :pending, -> { where(status: 'pending') }
  scope :in_progress, -> { where(status: 'in_progress') }
  scope :completed, -> { where(status: 'completed') }

  def status_name
    I18n.t("manager.ticket_services.statuses.#{status}", default: status)
  end

  def pending?
    status == 'pending'
  end

  def in_progress?
    status == 'in_progress'
  end

  def completed?
    status == 'completed'
  end

  def start!(manager)
    transaction do
      update!(
        status: 'in_progress',
        manager: manager,
        started_at: Time.current
      )
      ticket.start_serving! if ticket.called?
    end
  end

  def complete!(result = 'success')
    update!(
      status: 'completed',
      result: result,
      completed_at: Time.current
    )
  end

  def duration_minutes
    return nil unless started_at && completed_at

    ((completed_at - started_at) / 60).round
  end
end
