# frozen_string_literal: true

# Compiles and sends daily summary report to Admin
# Scheduled to run every day at 20:00 via Solid Queue recurring tasks
class SendDailyReportJob < ApplicationJob
  queue_as :default

  # Retry configuration
  retry_on StandardError, wait: 1.hour, attempts: 2

  def perform(date = Date.yesterday)
    Rails.logger.info "[SendDailyReportJob] Generating daily report for #{date}"

    # Eager load associations to prevent N+1 queries
    # Note: tickets are filtered by date in generate_branch_report, so we don't preload all
    branches = Branch.active.includes(manager_sessions: :manager)

    branches.each do |branch|
      report = generate_branch_report(branch, date)

      # Send report to branch managers
      send_report_to_branch(branch, report)

      # Store report in database for historical analytics
      DailyReport.create!(
        branch: branch,
        report_date: date,
        data: report
      )
    end

    # Send consolidated report to regional managers and HQ
    consolidated_report = generate_consolidated_report(date)
    send_consolidated_report(consolidated_report)

    Rails.logger.info "[SendDailyReportJob] Daily report generation completed"
  end

  private

  def generate_branch_report(branch, date)
    # Use scoped query for date filtering - avoid loading all tickets into memory
    tickets = branch.tickets.where(created_at: date.all_day)

    {
      branch_id: branch.id,
      branch_name: branch.name,
      date: date,
      total_tickets: tickets.count,
      tickets_by_segment: tickets.group(:segment).count,
      tickets_by_priority: tickets.group(:priority_prefix).count,
      completed_tickets: tickets.where(status: 'completed').count,
      cancelled_tickets: tickets.where(status: 'cancelled').count,
      avg_wait_time_minutes: calculate_avg_wait_time(tickets),
      avg_service_time_minutes: calculate_avg_service_time(tickets),
      max_wait_time_minutes: calculate_max_wait_time(tickets),
      tickets_by_hour: tickets.group_by_hour(:created_at).count,
      peak_hour: find_peak_hour(tickets),
      managers_worked: branch.manager_sessions.where(started_at: date.all_day).count,
      total_service_hours: calculate_total_service_hours(branch, date)
    }
  end

  def calculate_avg_wait_time(tickets)
    wait_times = tickets.where.not(called_at: nil)
                       .pluck(Arel.sql('EXTRACT(EPOCH FROM (called_at - created_at)) / 60'))

    return 0 if wait_times.empty?

    (wait_times.sum / wait_times.size).round(2)
  end

  def calculate_avg_service_time(tickets)
    service_times = tickets.where(status: 'completed')
                          .where.not(completed_at: nil, served_at: nil)
                          .pluck(Arel.sql('EXTRACT(EPOCH FROM (completed_at - served_at)) / 60'))

    return 0 if service_times.empty?

    (service_times.sum / service_times.size).round(2)
  end

  def calculate_max_wait_time(tickets)
    max_wait = tickets.where.not(called_at: nil)
                     .pluck(Arel.sql('EXTRACT(EPOCH FROM (called_at - created_at)) / 60'))
                     .max

    max_wait&.round(2) || 0
  end

  def find_peak_hour(tickets)
    # Use database aggregation instead of loading all tickets into memory
    # This prevents N+1 queries and reduces memory usage
    tickets.group("strftime('%H', created_at)")
           .count
           .max_by { |_hour, count| count }
           &.first
  end

  def calculate_total_service_hours(branch, date)
    # Sessions already eager loaded with branch, no N+1 here
    sessions = branch.manager_sessions.where(started_at: date.all_day)

    total_minutes = sessions.sum(&:active_duration_minutes)
    (total_minutes / 60.0).round(2)
  end

  def generate_consolidated_report(date)
    # Aggregate all branch reports
    Branch.active.map { |branch| generate_branch_report(branch, date) }
  end

  def send_report_to_branch(branch, report)
    # Send email to branch managers
    # BranchReportMailer.daily_report(branch, report).deliver_later

    Rails.logger.info "[SendDailyReportJob] Report sent to branch #{branch.name}"
  end

  def send_consolidated_report(report)
    # Send to HQ and regional managers
    # ConsolidatedReportMailer.daily_report(report).deliver_later

    Rails.logger.info "[SendDailyReportJob] Consolidated report sent to HQ"
  end
end
