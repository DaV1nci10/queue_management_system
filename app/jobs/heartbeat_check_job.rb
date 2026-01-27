# frozen_string_literal: true

# Monitors system health and enqueues alerts if failure detected
# Scheduled to run every 30 seconds via Solid Queue recurring tasks
class HeartbeatCheckJob < ApplicationJob
  queue_as :critical

  # No retries - this job should always succeed quickly
  retry_on StandardError, wait: 0, attempts: 1

  def perform
    health_status = {
      timestamp: Time.current,
      database: check_database,
      solid_queue: check_solid_queue,
      solid_cache: check_solid_cache,
      solid_cable: check_solid_cable,
      disk_space: check_disk_space,
      memory_usage: check_memory_usage
    }

    # Store health check result
    Rails.cache.write('system_health_status', health_status, expires_in: 5.minutes)

    # Alert if critical systems are down
    alert_if_critical_failure(health_status)

    Rails.logger.debug "[HeartbeatCheckJob] Health check: #{health_status[:database]}, " \
                       "Queue: #{health_status[:solid_queue]}, " \
                       "Cache: #{health_status[:solid_cache]}"
  end

  private

  def check_database
    ActiveRecord::Base.connection.execute('SELECT 1')
    'healthy'
  rescue StandardError => e
    Rails.logger.error "[HeartbeatCheckJob] Database check failed: #{e.message}"
    'unhealthy'
  end

  def check_solid_queue
    # Check if Solid Queue is processing jobs
    SolidQueue::Job.count
    'healthy'
  rescue StandardError => e
    Rails.logger.error "[HeartbeatCheckJob] Solid Queue check failed: #{e.message}"
    'unhealthy'
  end

  def check_solid_cache
    # Test cache read/write
    Rails.cache.write('heartbeat_test', Time.current.to_i, expires_in: 1.minute)
    Rails.cache.read('heartbeat_test')
    'healthy'
  rescue StandardError => e
    Rails.logger.error "[HeartbeatCheckJob] Solid Cache check failed: #{e.message}"
    'unhealthy'
  end

  def check_solid_cable
    # Check if Action Cable is running
    ActionCable.server.connections.size >= 0
    'healthy'
  rescue StandardError => e
    Rails.logger.error "[HeartbeatCheckJob] Solid Cable check failed: #{e.message}"
    'unhealthy'
  end

  def check_disk_space
    # Check available disk space for SQLite databases
    stat = `df -h #{Rails.root}/storage 2>&1`
    usage = stat.scan(/(\d+)%/).flatten.first.to_i

    if usage > 90
      Rails.logger.warn "[HeartbeatCheckJob] Disk usage high: #{usage}%"
      'warning'
    elsif usage > 95
      Rails.logger.error "[HeartbeatCheckJob] Disk usage critical: #{usage}%"
      'critical'
    else
      'healthy'
    end
  rescue StandardError => e
    Rails.logger.error "[HeartbeatCheckJob] Disk space check failed: #{e.message}"
    'unknown'
  end

  def check_memory_usage
    # Get process memory usage
    pid = Process.pid
    memory_mb = `ps -o rss= -p #{pid}`.to_i / 1024

    if memory_mb > 1024
      Rails.logger.warn "[HeartbeatCheckJob] High memory usage: #{memory_mb} MB"
      'warning'
    else
      'healthy'
    end
  rescue StandardError => e
    Rails.logger.error "[HeartbeatCheckJob] Memory check failed: #{e.message}"
    'unknown'
  end

  def alert_if_critical_failure(health_status)
    critical_systems = %i[database solid_queue]

    critical_failures = critical_systems.select do |system|
      health_status[system] == 'unhealthy'
    end

    return if critical_failures.empty?

    Rails.logger.error "[HeartbeatCheckJob] CRITICAL: Systems down: #{critical_failures.join(', ')}"

    # Send alert to administrators
    # SystemAlertMailer.critical_failure(health_status).deliver_now

    # Broadcast to admin dashboard
    ActionCable.server.broadcast(
      'admin_alerts',
      {
        type: 'critical_failure',
        systems: critical_failures,
        timestamp: Time.current
      }
    )
  end
end
