# frozen_string_literal: true

require 'test_helper'

class TicketDailyResetTest < ActiveSupport::TestCase
  setup do
    @branch = branches(:main_branch)
    @customer1 = customers(:john)
    @customer2 = customers(:jane)
  end

  test 'ticket numbers reset daily' do
    # Day 1: Create ticket with number "A-001"
    travel_to Date.new(2026, 2, 26).beginning_of_day do
      ticket1 = Ticket.create!(
        branch: @branch,
        customer: @customer1,
        is_priority: false,
        status: 'waiting'
      )

      assert_equal 'A-001', ticket1.number
      assert ticket1.uuid.present?
    end

    # Day 2: Create ticket with same number "A-001" (should be allowed)
    travel_to Date.new(2026, 2, 27).beginning_of_day do
      ticket2 = Ticket.create!(
        branch: @branch,
        customer: @customer2,
        is_priority: false,
        status: 'waiting'
      )

      assert_equal 'A-001', ticket2.number
      assert ticket2.uuid.present?

      # UUIDs should be different
      ticket1_uuid = Ticket.where(created_at: Date.new(2026, 2, 26).all_day).first.uuid
      assert_not_equal ticket1_uuid, ticket2.uuid
    end
  end

  test 'ticket numbers are unique within same day' do
    travel_to Date.new(2026, 2, 26).beginning_of_day do
      ticket1 = Ticket.create!(
        branch: @branch,
        customer: @customer1,
        is_priority: false,
        status: 'waiting'
      )

      # Manually try to create duplicate (should fail validation)
      ticket2 = Ticket.new(
        branch: @branch,
        customer: @customer2,
        is_priority: false,
        status: 'waiting',
        number: 'A-001'  # Same number as ticket1
      )

      assert_not ticket2.valid?
      assert ticket2.errors[:number].any?
    end
  end

  test 'different branches can have same ticket number on same day' do
    other_branch = branches(:secondary_branch)

    travel_to Date.new(2026, 2, 26).beginning_of_day do
      ticket1 = Ticket.create!(
        branch: @branch,
        customer: @customer1,
        is_priority: false,
        status: 'waiting'
      )

      ticket2 = Ticket.create!(
        branch: other_branch,
        customer: @customer2,
        is_priority: false,
        status: 'waiting'
      )

      # Both should have "A-001" in their respective branches
      assert_equal 'A-001', ticket1.number
      assert_equal 'A-001', ticket2.number

      # But different UUIDs
      assert_not_equal ticket1.uuid, ticket2.uuid
    end
  end

  test 'priority and regular tickets have separate number sequences' do
    travel_to Date.new(2026, 2, 26).beginning_of_day do
      regular = Ticket.create!(
        branch: @branch,
        customer: @customer1,
        is_priority: false,
        status: 'waiting'
      )

      priority = Ticket.create!(
        branch: @branch,
        customer: @customer2,
        is_priority: true,
        status: 'waiting'
      )

      assert_equal 'A-001', regular.number
      assert_equal 'P-001', priority.number
    end
  end

  test 'ticket counters increment correctly throughout the day' do
    travel_to Date.new(2026, 2, 26).beginning_of_day do
      tickets = 5.times.map do |i|
        Ticket.create!(
          branch: @branch,
          customer: @customer1,
          is_priority: false,
          status: 'waiting'
        )
      end

      expected_numbers = %w[A-001 A-002 A-003 A-004 A-005]
      actual_numbers = tickets.map(&:number)

      assert_equal expected_numbers, actual_numbers
    end
  end

  test 'ticket created at end of day gets correct number' do
    # Create ticket at 23:59:59
    travel_to Date.new(2026, 2, 26, 23, 59, 59) do
      ticket1 = Ticket.create!(
        branch: @branch,
        customer: @customer1,
        is_priority: false,
        status: 'waiting'
      )

      assert_equal 'A-001', ticket1.number
    end

    # Create ticket at 00:00:01 next day
    travel_to Date.new(2026, 2, 27, 0, 0, 1) do
      ticket2 = Ticket.create!(
        branch: @branch,
        customer: @customer2,
        is_priority: false,
        status: 'waiting'
      )

      # Should reset to A-001
      assert_equal 'A-001', ticket2.number
    end
  end

  test 'uuid is automatically generated' do
    ticket = Ticket.create!(
      branch: @branch,
      customer: @customer1,
      is_priority: false,
      status: 'waiting'
    )

    assert ticket.uuid.present?
    assert ticket.uuid.match?(/\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z/i)
  end

  test 'uuid is unique across all tickets' do
    ticket1 = Ticket.create!(
      branch: @branch,
      customer: @customer1,
      is_priority: false,
      status: 'waiting'
    )

    ticket2 = Ticket.create!(
      branch: @branch,
      customer: @customer2,
      is_priority: false,
      status: 'waiting'
    )

    assert_not_equal ticket1.uuid, ticket2.uuid

    # Try to create ticket with duplicate UUID (should fail)
    ticket3 = Ticket.new(
      branch: @branch,
      customer: @customer1,
      is_priority: false,
      status: 'waiting',
      uuid: ticket1.uuid
    )

    assert_not ticket3.valid?
    assert ticket3.errors[:uuid].any?
  end

  test 'can find ticket by uuid across dates' do
    ticket1_uuid = nil

    # Day 1
    travel_to Date.new(2026, 2, 26).beginning_of_day do
      ticket1 = Ticket.create!(
        branch: @branch,
        customer: @customer1,
        is_priority: false,
        status: 'waiting'
      )
      ticket1_uuid = ticket1.uuid
    end

    # Day 2
    travel_to Date.new(2026, 2, 27).beginning_of_day do
      Ticket.create!(
        branch: @branch,
        customer: @customer2,
        is_priority: false,
        status: 'waiting'
      )
    end

    # Should be able to find Day 1 ticket by UUID
    found_ticket = Ticket.find_by(uuid: ticket1_uuid)
    assert found_ticket.present?
    assert_equal @customer1, found_ticket.customer
    assert_equal Date.new(2026, 2, 26), found_ticket.created_at.to_date
  end
end
