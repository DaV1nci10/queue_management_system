# frozen_string_literal: true

# Syncs data from external systems like Adata (CRM)
# Scheduled to run every 15 minutes via Solid Queue recurring tasks
class SyncExternalStatusJob < ApplicationJob
  queue_as :critical

  # Retry configuration - critical job
  retry_on StandardError, wait: 2.minutes, attempts: 5
  retry_on Net::ReadTimeout, wait: 1.minute, attempts: 3

  def perform
    Rails.logger.info "[SyncExternalStatusJob] Starting external data sync"

    sync_manager_data
    sync_customer_segments
    sync_branch_services
    update_sync_status

    Rails.logger.info "[SyncExternalStatusJob] External data sync completed"
  end

  private

  def sync_manager_data
    # Sync manager roles and branch assignments from CRM
    begin
      crm_managers = fetch_crm_managers

      crm_managers.each do |crm_manager|
        manager = Manager.find_or_initialize_by(email: crm_manager[:email])

        manager.assign_attributes(
          name: crm_manager[:name],
          role: crm_manager[:role],
          branch_id: crm_manager[:branch_id],
          active: crm_manager[:active]
        )

        manager.save! if manager.changed?
      end

      Rails.logger.info "[SyncExternalStatusJob] Synced #{crm_managers.size} managers"
    rescue StandardError => e
      Rails.logger.error "[SyncExternalStatusJob] Manager sync failed: #{e.message}"
      raise
    end
  end

  def sync_customer_segments
    # Update customer premier status from CRM
    begin
      premier_iins = fetch_premier_customers

      # Update existing customers
      Customer.where(iin: premier_iins).update_all(segment: 'premier')

      # Mark non-premier
      Customer.where.not(iin: premier_iins)
              .where(segment: 'premier')
              .update_all(segment: 'individual')

      Rails.logger.info "[SyncExternalStatusJob] Synced #{premier_iins.size} premier customers"
    rescue StandardError => e
      Rails.logger.error "[SyncExternalStatusJob] Customer segment sync failed: #{e.message}"
      # Don't raise - non-critical
    end
  end

  def sync_branch_services
    # Sync available services per branch from CRM
    begin
      crm_services = fetch_crm_branch_services

      crm_services.each do |branch_id, service_ids|
        branch = Branch.find_by(id: branch_id)
        next unless branch

        # Clear old associations
        BranchService.where(branch_id: branch_id).delete_all

        # Create new associations
        service_ids.each do |service_id|
          BranchService.create!(branch_id: branch_id, service_id: service_id)
        end
      end

      Rails.logger.info "[SyncExternalStatusJob] Synced services for #{crm_services.size} branches"
    rescue StandardError => e
      Rails.logger.error "[SyncExternalStatusJob] Branch services sync failed: #{e.message}"
      raise
    end
  end

  def fetch_crm_managers
    # Call CRM API to get manager data
    # response = HTTParty.get(
    #   "#{ENV['CRM_API_URL']}/api/managers",
    #   headers: { 'Authorization' => "Bearer #{ENV['CRM_API_TOKEN']}" }
    # )
    #
    # return [] unless response.success?
    # response.parsed_response['managers']

    # Stub for development
    []
  rescue StandardError => e
    Rails.logger.error "[SyncExternalStatusJob] Failed to fetch CRM managers: #{e.message}"
    []
  end

  def fetch_premier_customers
    # Call CRM API to get premier customer IINs
    # response = HTTParty.get(
    #   "#{ENV['CRM_API_URL']}/api/customers/premier",
    #   headers: { 'Authorization' => "Bearer #{ENV['CRM_API_TOKEN']}" }
    # )
    #
    # return [] unless response.success?
    # response.parsed_response['iins']

    # Stub for development
    []
  rescue StandardError => e
    Rails.logger.error "[SyncExternalStatusJob] Failed to fetch premier customers: #{e.message}"
    []
  end

  def fetch_crm_branch_services
    # Call CRM API to get branch service mappings
    # response = HTTParty.get(
    #   "#{ENV['CRM_API_URL']}/api/branches/services",
    #   headers: { 'Authorization' => "Bearer #{ENV['CRM_API_TOKEN']}" }
    # )
    #
    # return {} unless response.success?
    # response.parsed_response['branch_services']

    # Stub for development
    {}
  rescue StandardError => e
    Rails.logger.error "[SyncExternalStatusJob] Failed to fetch branch services: #{e.message}"
    {}
  end

  def update_sync_status
    # Store last successful sync timestamp
    Rails.cache.write('last_external_sync', Time.current, expires_in: 1.hour)

    # Broadcast sync status to admin dashboard
    ActionCable.server.broadcast(
      'admin_system_status',
      {
        type: 'external_sync_complete',
        timestamp: Time.current
      }
    )
  end
end
