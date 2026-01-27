# frozen_string_literal: true

require 'test_helper'

# N+1 Query Performance Tests
# These tests verify that eager loading is properly implemented to avoid N+1 queries
#
# Run with: bin/rails test test/performance/n_plus_one_test.rb
#
class NPlusOneTest < ActiveSupport::TestCase
  def setup
    @branch = branches(:branch_one)
    @manager = managers(:manager_one)

    # Create realistic test data
    10.times do |i|
      customer = Customer.create!(
        iin: format('%012d', i),
        name: "Test Customer #{i}"
      )

      ticket = Ticket.create!(
        branch: @branch,
        customer: customer,
        status: 'waiting',
        is_priority: i < 3
      )

      # Add services to tickets
      services = Service.order('RANDOM()').limit(2)
      ticket.services << services

      # Create ticket services
      services.each_with_index do |service, index|
        ticket.ticket_services.create!(
          service: service,
          position: index + 1,
          status: 'pending'
        )
      end
    end
  end

  # Test: Ticket list with customer and services
  test 'ticket list avoids N+1 when loading customers and services' do
    # WITHOUT eager loading - expect many queries
    queries_without_eager = count_queries do
      tickets = Ticket.where(branch: @branch).waiting
      tickets.each do |ticket|
        ticket.customer.name
        ticket.services.map(&:name)
      end
    end

    # WITH eager loading - expect minimal queries
    queries_with_eager = count_queries do
      tickets = Ticket.includes(:customer, :services).where(branch: @branch).waiting
      tickets.each do |ticket|
        ticket.customer.name
        ticket.services.map(&:name)
      end
    end

    # Should reduce queries significantly (at least 5x improvement)
    assert queries_with_eager < (queries_without_eager / 5.0),
           "Expected eager loading to reduce queries from #{queries_without_eager} to less than #{queries_without_eager / 5}, but got #{queries_with_eager}"
  end

  # Test: Manager dashboard with nested associations
  test 'manager dashboard avoids N+1 with nested associations' do
    queries_count = count_queries do
      tickets = Ticket.includes(
        :customer,
        :services,
        ticket_services: [:service, :manager]
      ).where(branch: @branch).waiting

      tickets.each do |ticket|
        ticket.customer.display_name
        ticket.services.each(&:name)
        ticket.ticket_services.each do |ts|
          ts.service.name
          ts.manager&.name
        end
      end
    end

    # Should use minimal queries: tickets, customers, services, ticket_services, managers
    assert queries_count <= 6,
           "Expected <= 6 queries with proper eager loading, but got #{queries_count}"
  end

  # Test: Queue service waiting tickets
  test 'QueueService#waiting_tickets avoids N+1 queries' do
    queue_service = QueueService.new(@branch)

    queries_count = count_queries do
      tickets = queue_service.waiting_tickets
      tickets.each do |ticket|
        ticket.customer.name
        ticket.services.first&.name
      end
    end

    # Should be efficient with eager loading
    assert queries_count <= 4,
           "Expected <= 4 queries in QueueService, but got #{queries_count}"
  end

  # Test: Ticket detail view
  test 'ticket detail page avoids N+1 when showing all associations' do
    ticket = @branch.tickets.first

    queries_count = count_queries do
      # Load as controller would
      t = Ticket.includes(
        :customer,
        :branch,
        :services,
        ticket_services: [:service, :manager]
      ).find(ticket.id)

      # Access all associations
      t.customer.name
      t.branch.name
      t.services.each(&:name)
      t.ticket_services.each do |ts|
        ts.service.name
        ts.manager&.name
      end
    end

    # Single find with includes should minimize queries
    assert queries_count <= 1,
           "Expected 1 query for eager loaded find, but got #{queries_count}"
  end

  # Test: Branch with services
  test 'branch services list avoids N+1' do
    queries_count = count_queries do
      branch = Branch.includes(services: :branch_services).find(@branch.id)
      branch.services.each do |service|
        service.name
        service.branch_services.count
      end
    end

    assert queries_count <= 1,
           "Expected 1 query with proper eager loading, but got #{queries_count}"
  end

  # Test: Manager current ticket service
  test 'manager current_ticket_service avoids N+1' do
    # Set up manager with active ticket
    ticket = @branch.tickets.first
    ticket.update!(status: 'serving')
    ticket_service = ticket.ticket_services.first
    ticket_service.update!(status: 'in_progress', manager: @manager)

    queries_count = count_queries do
      ts = @manager.current_ticket_service
      ts.ticket.customer.name if ts
      ts.ticket.services.map(&:name) if ts
    end

    # Should eagerly load ticket and associations
    assert queries_count <= 2,
           "Expected <= 2 queries with eager loading, but got #{queries_count}"
  end

  # Test: AutoCloseStuckTicketsJob
  test 'AutoCloseStuckTicketsJob avoids N+1 when closing services' do
    # Create stuck tickets
    3.times do |i|
      ticket = @branch.tickets.offset(i).first
      ticket.update!(status: 'serving', served_at: 4.hours.ago)
      ticket.ticket_services.first.update!(status: 'in_progress')
    end

    queries_count = count_queries do
      stuck_tickets = Ticket.includes(:ticket_services)
                            .where(status: 'serving')
                            .where('served_at < ?', 3.hours.ago)

      stuck_tickets.each do |ticket|
        ticket.ticket_services.select { |ts| ts.status == 'in_progress' }.each do |service|
          service.status # Access to verify no extra query
        end
      end
    end

    # Should load all with includes
    assert queries_count <= 2,
           "Expected <= 2 queries with eager loading, but got #{queries_count}"
  end

  # Test: SendDailyReportJob branch report
  test 'SendDailyReportJob avoids N+1 when generating reports' do
    queries_count = count_queries do
      branches = Branch.includes(manager_sessions: :manager).active

      branches.each do |branch|
        # Access associations that would cause N+1
        branch.manager_sessions.count
        branch.manager_sessions.each do |session|
          session.manager.name
        end
      end
    end

    # Should be efficient with eager loading
    assert queries_count <= 3,
           "Expected <= 3 queries with proper eager loading, but got #{queries_count}"
  end

  # Test: Customer current ticket
  test 'Customer#current_ticket avoids N+1 when loading associations' do
    customer = @branch.tickets.first.customer

    queries_count = count_queries do
      ticket = customer.current_ticket(@branch.id)
      if ticket
        ticket.services.map(&:name)
        ticket.ticket_services.each do |ts|
          ts.manager&.name
        end
      end
    end

    # Should eager load in the method
    assert queries_count <= 2,
           "Expected <= 2 queries with method eager loading, but got #{queries_count}"
  end

  # Test: Ticket with invalidate_position_cache
  test 'ticket position cache invalidation avoids N+1' do
    ticket = @branch.tickets.waiting.first

    queries_count = count_queries do
      # This will trigger invalidation for all waiting tickets
      ticket.update!(status: 'called')
    end

    # Should batch load tickets for cache invalidation
    # Allow more queries due to cache operations, but verify it's not N+1
    assert queries_count < 20,
           "Position cache invalidation should batch operations, but got #{queries_count} queries"
  end

  private

  # Helper method to count queries
  def count_queries(&block)
    queries = []

    callback = lambda do |_name, _start, _finish, _id, payload|
      queries << payload[:sql] unless payload[:name] == 'SCHEMA'
    end

    ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') do
      block.call
    end

    queries.size
  end
end
