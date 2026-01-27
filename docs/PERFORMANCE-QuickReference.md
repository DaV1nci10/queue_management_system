# Performance Quick Reference Card

## N+1 Query Prevention Cheatsheet

### Quick Decision Tree

```
Need to load associations?
├─ YES → Use `includes`
│   ├─ Need to filter on association? → Use `eager_load` or `joins` + `includes`
│   ├─ Has many with large dataset? → Use `preload`
│   └─ Simple case? → Use `includes` (default choice)
└─ NO → Use plain query
```

---

## Common Patterns

### 1. Ticket Queries

```ruby
# ✅ Queue Display
Ticket.includes(:customer, :services).waiting.by_priority

# ✅ Dashboard with Managers
Ticket.includes(
  :customer,
  :branch,
  ticket_services: [:service, :manager]
).waiting

# ✅ Detail View
Ticket.includes(
  :customer,
  :branch,
  :services,
  ticket_services: [:service, :manager]
).find(id)

# ✅ Analytics
Ticket.includes(:branch, :customer, ticket_services: :service)
      .where(created_at: date_range)
```

### 2. Manager Queries

```ruby
# ✅ Manager List
Manager.includes(:branch, :services).active

# ✅ Manager Dashboard
Manager.includes(
  :branch,
  :services,
  ticket_services: { ticket: [:customer, :services] }
).active

# ✅ Current Ticket Service
manager.ticket_services
       .includes(ticket: [:customer, :services])
       .where(status: 'in_progress')
       .first
```

### 3. Branch Queries

```ruby
# ✅ Branch with Services
Branch.includes(services: :branch_services).find(id)

# ✅ Branch Dashboard
Branch.includes(
  services: :branch_services,
  managers: [:services, :ticket_services],
  tickets: [:customer, :services]
).find(id)
```

### 4. Customer Queries

```ruby
# ✅ Customer with Recent Tickets
Customer.includes(tickets: [:branch, :services])
        .where('tickets.created_at > ?', 7.days.ago)

# ✅ Current Ticket
customer.tickets
        .includes(:services, ticket_services: :manager)
        .where(branch_id: branch_id, status: active_statuses)
        .first
```

---

## Model Scopes Reference

### Ticket Scopes

```ruby
# Use these pre-optimized scopes
Ticket.for_display        # waiting queue with associations
Ticket.for_dashboard      # comprehensive associations
Ticket.for_analytics      # minimal associations
Ticket.with_associations  # basic associations
```

### Manager Scopes

```ruby
Manager.with_associations  # branch and services
Manager.for_dashboard      # all associations with current work
```

---

## Controller Patterns

```ruby
# ✅ Index Action
def index
  @tickets = @branch.tickets
                    .includes(:customer, :services)
                    .page(params[:page])
end

# ✅ Show Action
def show
  @ticket = Ticket.includes(
              :customer,
              :branch,
              ticket_services: [:service, :manager]
            ).find(params[:id])
end

# ✅ Dashboard Action
def dashboard
  @waiting_tickets = @branch.tickets.for_dashboard.waiting
  @managers = Manager.for_dashboard.where(branch: @branch)
end
```

---

## Job Patterns

```ruby
# ✅ Batch Processing
def perform
  # Eager load for batch operations
  tickets = Ticket.includes(:ticket_services).where(...)

  tickets.find_each do |ticket|
    # No N+1: associations already loaded
    ticket.ticket_services.each { |ts| process(ts) }
  end
end

# ✅ Reporting
def generate_report
  # Use database aggregations
  tickets.group(:status).count

  # NOT: tickets.each { |t| ... } (loads all into memory)
end
```

---

## Service Object Pattern

```ruby
class QueueService
  def waiting_tickets
    # Always eager load in service methods
    branch.tickets
          .includes(:customer, :services, ticket_services: :manager)
          .waiting
          .by_priority
  end

  def queue_stats
    # Use database aggregations for stats
    {
      waiting_count: tickets.waiting.count,
      avg_wait: tickets.average('wait_time_seconds')
    }
  end
end
```

---

## Testing for N+1

```ruby
test 'avoids N+1 queries' do
  queries_count = count_queries do
    tickets = Ticket.includes(:customer, :services).all
    tickets.each { |t| t.customer.name }
  end

  assert queries_count <= 3, "Expected <=3 queries, got #{queries_count}"
end

private

def count_queries(&block)
  queries = []
  callback = lambda do |_, _, _, _, payload|
    queries << payload[:sql] unless payload[:name] == 'SCHEMA'
  end

  ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') do
    block.call
  end

  queries.size
end
```

---

## Performance Targets

| View Type | Max Queries | Target Load Time |
|-----------|-------------|------------------|
| List page | 5-10 | < 100ms |
| Detail page | 1-3 | < 50ms |
| Dashboard | 10-15 | < 200ms |
| Background job | N/A | Use `find_each` |

---

## Red Flags (N+1 Antipatterns)

```ruby
# ❌ BAD: N+1 in loop
tickets = Ticket.all
tickets.each do |ticket|
  ticket.customer.name      # N+1!
  ticket.services.count     # N+1!
end

# ❌ BAD: Nested associations without includes
@ticket = Ticket.find(id)
# View accesses: @ticket.ticket_services.each { |ts| ts.manager.name }
# N+1 on ticket_services AND managers!

# ❌ BAD: Loading all records for count
tickets = Ticket.where(...).all
count = tickets.count  # Loaded all records just to count!

# ❌ BAD: Ruby iteration for grouping
tickets.group_by(&:status).transform_values(&:count)
# Use: tickets.group(:status).count
```

---

## Quick Fixes

### Problem: N+1 in View
```ruby
# ❌ Controller
@tickets = Ticket.all

# ✅ Fix: Add includes
@tickets = Ticket.includes(:customer, :services).all
```

### Problem: Nested N+1
```ruby
# ❌ View accesses ticket.ticket_services.manager
@ticket = Ticket.find(id)

# ✅ Fix: Nested includes
@ticket = Ticket.includes(ticket_services: :manager).find(id)
```

### Problem: Association Filter
```ruby
# ❌ Won't use includes properly
Ticket.includes(:customer).where("customers.segment = 'premier'")

# ✅ Fix: Use eager_load
Ticket.eager_load(:customer).where(customers: { segment: 'premier' })
```

---

## Monitoring Commands

```bash
# Development: Enable query logging
rails console
ActiveRecord::Base.logger = Logger.new(STDOUT)

# Check query counts in tests
RUN_PERFORMANCE_TESTS=1 bin/rails test test/performance/

# Profile a specific action
# Add to controller:
around_action :profile_action, only: [:show]

def profile_action
  queries = []
  callback = lambda { |*args| queries << args }
  ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') do
    yield
  end
  Rails.logger.info "Query count: #{queries.size}"
end
```

---

## Resources

- Full Guide: `docs/PERFORMANCE-EagerLoading.md`
- Caching Strategy: `docs/OPTIMIZATION-PositionInQueue.md`
- Rails Guides: https://guides.rubyonrails.org/active_record_querying.html#eager-loading-associations

---

**Print this card and keep it handy while coding!**

Last Updated: January 26, 2026
