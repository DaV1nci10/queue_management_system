# frozen_string_literal: true

# Checks and prevents conflicts in assigned window numbers
# Scheduled to run every 30 seconds via Solid Queue recurring tasks
class WindowConflictCheckJob < ApplicationJob
  queue_as :critical

  # No retries for this job - it runs frequently
  discard_on StandardError do |_job, error|
    Rails.logger.error "[WindowConflictCheckJob] Error: #{error.message}"
  end

  def perform
    conflicts = detect_window_conflicts

    if conflicts.any?
      Rails.logger.warn "[WindowConflictCheckJob] Found #{conflicts.size} window conflicts"

      conflicts.each do |conflict|
        resolve_conflict(conflict)
      end
    end
  end

  private

  def detect_window_conflicts
    # Find sessions with duplicate window numbers in same branch
    ManagerSession.where(status: %w[active paused])
                  .select(:branch_id, :window_number)
                  .group(:branch_id, :window_number)
                  .having('COUNT(*) > 1')
                  .map { |result| { branch_id: result.branch_id, window_number: result.window_number } }
  end

  def resolve_conflict(conflict)
    sessions = ManagerSession.where(
      branch_id: conflict[:branch_id],
      window_number: conflict[:window_number],
      status: %w[active paused]
    ).order(:started_at)

    # Keep the first session, pause the others
    sessions.offset(1).each do |session|
      Rails.logger.warn "[WindowConflictCheckJob] Resolving conflict: " \
                        "Pausing session #{session.id} (manager: #{session.manager.email}, " \
                        "window: #{session.window_number})"

      session.pause! unless session.status_paused?

      # Notify manager via WebSocket
      ActionCable.server.broadcast(
        "manager_#{session.manager_id}",
        {
          type: 'window_conflict',
          message: "Окно #{session.window_number} уже занято. Ваша сессия приостановлена."
        }
      )
    end
  end
end
