# Performance Documentation Index

This directory contains comprehensive performance optimization documentation for the Queue Management System.

---

## 📚 Documentation Files

### 1. **PERFORMANCE-EagerLoading.md** (MAIN GUIDE)
**Purpose:** Complete guide to preventing N+1 queries through eager loading

**Contents:**
- Understanding N+1 queries with examples
- When to use `includes`, `preload`, `eager_load`
- Common N+1 patterns specific to our system
- Controller, Model, and Job examples
- Detection and monitoring techniques
- Testing strategies
- Performance benchmarks

**Target Audience:** All developers
**Length:** Comprehensive (270+ lines)

**Read this if:**
- You're new to the project
- You're implementing new features with database queries
- You're experiencing slow page loads
- You're writing background jobs

---

### 2. **OPTIMIZATION-PositionInQueue.md**
**Purpose:** Deep dive into queue position calculation optimization

**Contents:**
- Problem statement and optimization strategy
- Database indexing approach
- Query optimization techniques
- Solid Cache integration
- Performance improvements (10-20x faster)
- Real-time accuracy mechanisms
- Future optimization options

**Target Audience:** Advanced developers, architects
**Length:** Detailed technical documentation (274 lines)

**Read this if:**
- You're working on queue-related features
- You need to understand caching strategy
- You're optimizing database queries
- You're considering architectural changes

---

### 3. **PERFORMANCE-QuickReference.md** (CHEAT SHEET)
**Purpose:** Quick reference card for daily development

**Contents:**
- Decision tree for choosing eager loading methods
- Common query patterns (copy-paste ready)
- Model scopes reference
- Controller and job patterns
- Red flags and antipatterns
- Quick fixes for common issues
- Monitoring commands

**Target Audience:** All developers
**Length:** Quick reference (120+ lines)

**Read this if:**
- You need quick answers while coding
- You want to verify your query patterns
- You're reviewing code for N+1 issues
- You need copy-paste examples

---

## 🎯 Quick Start

### For New Developers
1. Read **PERFORMANCE-EagerLoading.md** (sections 1-3)
2. Keep **PERFORMANCE-QuickReference.md** open while coding
3. Reference specific patterns as needed

### For Code Reviews
1. Use **PERFORMANCE-QuickReference.md** "Red Flags" section
2. Check controller actions against patterns in section 4
3. Verify job implementations against section 6

### For Performance Issues
1. Check **OPTIMIZATION-PositionInQueue.md** for caching strategies
2. Review **PERFORMANCE-EagerLoading.md** section 7 (Detection)
3. Run tests from section 8

---

## 🔍 Key Concepts Summary

### N+1 Query Problem
```ruby
# ❌ BAD: 1 + 10 queries
tickets = Ticket.all.limit(10)
tickets.each { |t| t.customer.name }  # 10 extra queries!

# ✅ GOOD: 2 queries total
tickets = Ticket.includes(:customer).limit(10)
tickets.each { |t| t.customer.name }  # No extra queries!
```

### Performance Impact
- **Without eager loading:** 151 queries for 150 tickets (3.2s)
- **With eager loading:** 2 queries for 150 tickets (0.08s)
- **Improvement:** 40x faster!

### Most Common Patterns in Our System

| Scenario | Pattern |
|----------|---------|
| Queue display | `Ticket.includes(:customer, :services).waiting` |
| Manager dashboard | `Manager.includes(ticket_services: { ticket: :customer })` |
| Ticket detail | `Ticket.includes(:customer, ticket_services: [:service, :manager])` |
| Branch dashboard | `Branch.includes(services: :branch_services)` |

---

## 🛠️ Tools and Testing

### Development Tools
```ruby
# Add to Gemfile (development group)
gem 'bullet'  # Detects N+1 queries
```

### Run Performance Tests
```bash
# All performance tests
bin/rails test test/performance/

# Specific N+1 tests
bin/rails test test/performance/n_plus_one_test.rb

# With query logging
VERBOSE=1 bin/rails test test/performance/n_plus_one_test.rb
```

### Enable Query Logging
```bash
# In rails console
ActiveRecord::Base.logger = Logger.new(STDOUT)

# Then run any query to see SQL
Ticket.includes(:customer).first
```

---

## 📈 Performance Targets

| Metric | Target | Critical Threshold |
|--------|--------|-------------------|
| Queries per page | < 10 | > 20 |
| Page load time | < 100ms | > 500ms |
| Dashboard load | < 200ms | > 1s |
| Cache hit rate | > 70% | < 50% |

---

## 🚀 Implementation Examples

### Example 1: Basic Controller Action
```ruby
# app/controllers/tickets_controller.rb
def index
  @tickets = @branch.tickets
                    .includes(:customer, :services)
                    .page(params[:page])
end
```

### Example 2: Service Object
```ruby
# app/services/queue_service.rb
class QueueService
  def waiting_tickets
    branch.tickets
          .includes(:customer, :services, ticket_services: :manager)
          .waiting
          .by_priority
  end
end
```

### Example 3: Background Job
```ruby
# app/jobs/auto_close_stuck_tickets_job.rb
def perform
  tickets = Ticket.includes(:ticket_services).stuck

  tickets.find_each do |ticket|
    ticket.ticket_services.each { |ts| ts.complete! }
  end
end
```

---

## 🔗 Related Files

### Implementation Files
- `/app/services/queue_service.rb` - Example service with eager loading
- `/app/services/redirect_service.rb` - Complex multi-step operations
- `/test/performance/n_plus_one_test.rb` - Performance test suite

### Model Scopes
All models now include optimized scopes:
- `Ticket.for_display` - Queue display
- `Ticket.for_dashboard` - Dashboard with all associations
- `Ticket.for_analytics` - Minimal associations for reports
- `Manager.for_dashboard` - Manager dashboard data

### Controllers Updated
All controllers have been updated with eager loading:
- `TicketsController`
- `BranchesController`
- `Managers::QueuesController`
- `Managers::TicketServicesController`

---

## 🎓 Learning Resources

### Internal Documentation
1. **PERFORMANCE-EagerLoading.md** - Start here (comprehensive)
2. **PERFORMANCE-QuickReference.md** - Quick reference
3. **OPTIMIZATION-PositionInQueue.md** - Advanced caching

### External Resources
- [Rails Guides - Active Record Querying](https://guides.rubyonrails.org/active_record_querying.html#eager-loading-associations)
- [Rails Performance Workshop](https://www.speedshop.co/2015/05/27/100-ms-to-glass-with-rails-and-turbolinks.html)
- [Bullet Gem Documentation](https://github.com/flyerhzm/bullet)

---

## 📝 Maintenance

### When to Update This Documentation
- Adding new models with associations
- Implementing new query patterns
- Discovering new N+1 scenarios
- Performance benchmarks change significantly

### How to Contribute
1. Test your queries for N+1 issues
2. Document new patterns in PERFORMANCE-EagerLoading.md
3. Add examples to PERFORMANCE-QuickReference.md
4. Update performance benchmarks if improved

---

## 💡 Pro Tips

1. **Always use `includes` by default** - Rails optimizes automatically
2. **Test with realistic data** - 1 record won't show N+1 issues
3. **Profile in development** - Enable Bullet gem
4. **Monitor in production** - Log slow queries (>100ms)
5. **Combine with caching** - Eager loading + Solid Cache = fastest

---

## 🎯 Quick Checklist

Before deploying code, verify:
- [ ] Controllers use `includes` for associations accessed in views
- [ ] Jobs use `includes` or `preload` for batch operations
- [ ] Service objects eager load all needed associations
- [ ] Model scopes include eager loading when appropriate
- [ ] Tests verify query counts are within targets
- [ ] No Ruby iteration where SQL aggregation can be used

---

## 📞 Support

**Questions about performance?**
- Check PERFORMANCE-QuickReference.md first
- Review examples in PERFORMANCE-EagerLoading.md
- Run performance tests to verify
- Ask in #dev-performance channel

**Found a new N+1 pattern?**
- Document it in PERFORMANCE-EagerLoading.md section 3
- Add test case in test/performance/n_plus_one_test.rb
- Share in team standup

---

**Last Updated:** January 26, 2026
**Maintained By:** Development Team
**Version:** 1.0
