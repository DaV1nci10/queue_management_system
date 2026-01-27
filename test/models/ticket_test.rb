require 'test_helper'

class TicketTest < ActiveSupport::TestCase
  setup do
    @branch = Branch.create!(name: 'Test Branch', code: 'TEST001')
    @service = Service.create!(name: 'Test Service', code: 'SVC001')
    @branch_service = BranchService.create!(branch: @branch, service: @service)
    # Valid IIN: 900101300047 (Male born 1990-01-01, check digit valid)
    @customer = Customer.create!(iin: '900101300047', name: 'Test Customer')
  end

  test 'generates ticket number on create' do
    ticket = Ticket.create!(branch: @branch, customer: @customer)

    assert ticket.number.present?
    assert_match(/\A[AP]-\d{3}\z/, ticket.number)
  end

  test 'priority tickets get P prefix' do
    ticket = Ticket.create!(branch: @branch, customer: @customer, is_priority: true)

    assert ticket.number.start_with?('P-')
  end

  test 'regular tickets get A prefix' do
    ticket = Ticket.create!(branch: @branch, customer: @customer, is_priority: false)

    assert ticket.number.start_with?('A-')
  end

  test 'status transitions work correctly' do
    ticket = Ticket.create!(branch: @branch, customer: @customer)

    assert_equal 'waiting', ticket.status
    assert ticket.waiting?

    ticket.call!
    assert_equal 'called', ticket.status
    assert ticket.called?
    assert ticket.called_at.present?

    ticket.start_serving!
    assert_equal 'serving', ticket.status
    assert ticket.serving?
    assert ticket.served_at.present?

    ticket.complete!
    assert_equal 'completed', ticket.status
    assert ticket.completed?
    assert ticket.completed_at.present?
  end

  test 'people_ahead counts correctly' do
    ticket1 = Ticket.create!(branch: @branch, customer: @customer)
    # Valid IIN: 910202300157
    customer2 = Customer.create!(iin: '910202300157', name: 'Customer 2')
    ticket2 = Ticket.create!(branch: @branch, customer: customer2)

    assert_equal 0, ticket1.people_ahead
    assert_equal 1, ticket2.people_ahead
  end

  test 'priority tickets are ahead of regular tickets' do
    # Create regular ticket first
    ticket1 = Ticket.create!(branch: @branch, customer: @customer, is_priority: false)

    # Create priority ticket second
    # Valid IIN: 920303300267
    customer2 = Customer.create!(iin: '920303300267', name: 'Customer 2')
    ticket2 = Ticket.create!(branch: @branch, customer: customer2, is_priority: true)

    # Priority ticket should have 0 people ahead
    assert_equal 0, ticket2.people_ahead
    # Regular ticket should have priority ticket ahead
    assert_equal 1, ticket1.people_ahead
  end

  test 'by_priority scope orders correctly' do
    ticket1 = Ticket.create!(branch: @branch, customer: @customer, is_priority: false)
    # Valid IIN: 930404300377
    customer2 = Customer.create!(iin: '930404300377', name: 'Customer 2')
    ticket2 = Ticket.create!(branch: @branch, customer: customer2, is_priority: true)

    ordered = @branch.tickets.waiting.by_priority

    assert_equal ticket2, ordered.first
    assert_equal ticket1, ordered.last
  end
end
