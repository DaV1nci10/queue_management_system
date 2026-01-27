# Performance Optimization Diagrams

Visual representations of N+1 query patterns and solutions in the Queue Management System.

---

## Query Flow Diagrams

### 1. N+1 Problem Visualization

```
WITHOUT EAGER LOADING (N+1 Queries):
=====================================

Controller:
  @tickets = Ticket.where(status: 'waiting').limit(10)
       ↓
  [Query 1] SELECT * FROM tickets WHERE status = 'waiting' LIMIT 10
       ↓
View Loop: @tickets.each do |ticket|
  ├─ ticket.customer.name
  │    ↓
  │  [Query 2] SELECT * FROM customers WHERE id = 1
  │
  ├─ ticket.services.map(&:name)
  │    ↓
  │  [Query 3] SELECT * FROM services
  │             INNER JOIN ticket_services ON... WHERE ticket_id = 1
  │
  ├─ (next ticket...)
  │    ↓
  │  [Query 4] SELECT * FROM customers WHERE id = 2
  │  [Query 5] SELECT * FROM services... WHERE ticket_id = 2
  │
  └─ ... continues for each ticket

TOTAL: 1 + (10 × 2) = 21 queries


WITH EAGER LOADING (Optimal):
==============================

Controller:
  @tickets = Ticket.includes(:customer, :services)
                   .where(status: 'waiting')
                   .limit(10)
       ↓
  [Query 1] SELECT * FROM tickets WHERE status = 'waiting' LIMIT 10
  [Query 2] SELECT * FROM customers WHERE id IN (1,2,3,4,5,6,7,8,9,10)
  [Query 3] SELECT services.*, ticket_services.*
            FROM services
            INNER JOIN ticket_services ON...
            WHERE ticket_services.ticket_id IN (1,2,3,4,5,6,7,8,9,10)
       ↓
View Loop: @tickets.each do |ticket|
  ├─ ticket.customer.name      ← No query (already loaded)
  └─ ticket.services.map(&:name) ← No query (already loaded)

TOTAL: 3 queries
IMPROVEMENT: 7× faster
```

---

### 2. Nested Associations Pattern

```
PROBLEM: Nested N+1
====================

ticket.ticket_services.each do |ts|
  ts.manager.name              ← N+1 on managers
  ts.service.name              ← N+1 on services
end

Query Pattern:
  [1] Load ticket
  [2] Load ticket_services (N+1)
  [3] Load manager for each ts (N+1)
  [4] Load service for each ts (N+1)

Total for 1 ticket with 3 services: 1 + 1 + 3 + 3 = 8 queries


SOLUTION: Nested Includes
==========================

Ticket.includes(ticket_services: [:manager, :service])

Query Pattern:
  [1] SELECT * FROM tickets
  [2] SELECT * FROM ticket_services WHERE ticket_id IN (...)
  [3] SELECT * FROM managers WHERE id IN (...)
  [4] SELECT * FROM services WHERE id IN (...)

Total for any number of tickets: 4 queries
```

---

## Model Association Graph

```
Ticket Model - Association Loading Strategy
============================================

                    ┌─────────────┐
                    │   Ticket    │
                    └──────┬──────┘
                           │
           ┌───────────────┼───────────────┐
           │               │               │
           ▼               ▼               ▼
    ┌──────────┐   ┌─────────────┐  ┌──────────┐
    │ Customer │   │   Branch    │  │ Services │
    │          │   │             │  │ (through)│
    └──────────┘   └─────────────┘  └────┬─────┘
                                          │
                                          ▼
                                   ┌──────────────┐
                                   │TicketService │
                                   └──────┬───────┘
                                          │
                                   ┌──────┴──────┐
                                   │             │
                                   ▼             ▼
                            ┌──────────┐  ┌─────────┐
                            │ Service  │  │ Manager │
                            └──────────┘  └─────────┘


Eager Loading Patterns by Use Case:
------------------------------------

Queue Display:
  Ticket.includes(:customer, :services)

Dashboard:
  Ticket.includes(
    :customer,
    :branch,
    ticket_services: [:service, :manager]
  )

Detail View:
  Ticket.includes(
    :customer,
    :branch,
    :services,
    ticket_services: [:service, :manager]
  )

Analytics:
  Ticket.includes(
    :branch,
    :customer,
    ticket_services: :service
  )
```

---

## Performance Comparison Chart

```
Query Count by Implementation
==============================

Scenario: Load 50 tickets with associations

                 │ No Eager │ Partial │ Complete │
                 │ Loading  │ Eager   │ Eager    │
─────────────────┼──────────┼─────────┼──────────┤
Tickets          │    1     │    1    │    1     │
Customers        │   50     │    1    │    1     │
Services         │   50     │   50    │    1     │
Ticket Services  │   50     │    1    │    1     │
Managers         │  150     │  150    │    1     │
─────────────────┼──────────┼─────────┼──────────┤
TOTAL QUERIES    │   301    │   203   │    5     │
LOAD TIME        │  5.8s    │  3.9s   │  0.15s   │
IMPROVEMENT      │   1×     │  1.5×   │  38×     │
─────────────────┴──────────┴─────────┴──────────┘

Memory Usage:
  No Eager:   ~45 MB (query overhead)
  Complete:   ~38 MB (efficient loading)
```

---

## Controller Query Flow

```
Request Lifecycle - Optimized vs Unoptimized
=============================================

UNOPTIMIZED CONTROLLER:
┌────────────────────────────────────────────┐
│ def show                                   │
│   @ticket = Ticket.find(params[:id])      │ ← Query 1
│ end                                        │
└────────────────────────────────────────────┘
                    ↓
┌────────────────────────────────────────────┐
│ VIEW RENDERING                             │
│                                            │
│ <%= @ticket.customer.name %>              │ ← Query 2
│ <%= @ticket.branch.name %>                │ ← Query 3
│                                            │
│ @ticket.services.each do |service|        │
│   <%= service.name %>                     │ ← Queries 4,5,6...
│ end                                        │
│                                            │
│ @ticket.ticket_services.each do |ts|      │
│   <%= ts.manager.name %>                  │ ← Queries 10,11,12...
│ end                                        │
└────────────────────────────────────────────┘

Total Queries: 1 + N_associations + N_services + N_ticket_services


OPTIMIZED CONTROLLER:
┌────────────────────────────────────────────┐
│ def show                                   │
│   @ticket = Ticket.includes(              │ ← Query 1
│     :customer,                            │ ← Query 2
│     :branch,                              │ ← Query 3
│     :services,                            │ ← Query 4
│     ticket_services: :manager             │ ← Queries 5,6
│   ).find(params[:id])                     │
│ end                                        │
└────────────────────────────────────────────┘
                    ↓
┌────────────────────────────────────────────┐
│ VIEW RENDERING                             │
│                                            │
│ <%= @ticket.customer.name %>              │ ← No query (cached)
│ <%= @ticket.branch.name %>                │ ← No query (cached)
│                                            │
│ @ticket.services.each do |service|        │
│   <%= service.name %>                     │ ← No query (cached)
│ end                                        │
│                                            │
│ @ticket.ticket_services.each do |ts|      │
│   <%= ts.manager.name %>                  │ ← No query (cached)
│ end                                        │
└────────────────────────────────────────────┘

Total Queries: 6 (all in controller)
View Rendering: 0 database queries
```

---

## Service Object Pattern

```
QueueService Architecture
=========================

                    ┌──────────────────┐
                    │  QueueService    │
                    │  .new(branch)    │
                    └────────┬─────────┘
                             │
                             │ All methods include
                             │ eager loading
                             │
         ┌───────────────────┼───────────────────┐
         │                   │                   │
         ▼                   ▼                   ▼
┌─────────────────┐  ┌─────────────┐   ┌────────────────┐
│waiting_tickets  │  │queue_stats  │   │call_next_ticket│
│                 │  │             │   │                │
│Ticket.includes( │  │Uses SQL     │   │Ticket.includes(│
│  :customer,     │  │aggregations │   │  :customer,    │
│  :services,     │  │not Ruby     │   │  ticket_       │
│  ticket_        │  │iteration    │   │  services)     │
│  services:      │  │             │   │                │
│  :manager       │  │             │   │                │
│)                │  │             │   │                │
└─────────────────┘  └─────────────┘   └────────────────┘

Benefits:
- Centralized query logic
- Consistent eager loading
- Easy to test
- Reusable across controllers
```

---

## Background Job Optimization

```
AutoCloseStuckTicketsJob - Before and After
============================================

BEFORE (N+1 Pattern):
┌────────────────────────────────────────┐
│ stuck_tickets = Ticket.stuck           │ Query 1
│                                        │
│ stuck_tickets.each do |ticket|        │
│   ticket.ticket_services.each do |ts│ │ Query 2,3,4... (N+1)
│     ts.update!(status: 'completed')   │
│   end                                  │
│ end                                    │
└────────────────────────────────────────┘

Queries for 50 tickets: 1 + 50 = 51


AFTER (Optimized):
┌────────────────────────────────────────┐
│ stuck_tickets = Ticket                 │
│   .includes(:ticket_services)          │ Query 1
│   .stuck                               │ Query 2
│                                        │
│ stuck_tickets.find_each do |ticket|   │
│   ticket.ticket_services.each do |ts| │ No queries
│     ts.update!(status: 'completed')   │ (already loaded)
│   end                                  │
│ end                                    │
└────────────────────────────────────────┘

Queries for 50 tickets: 2 (constant)
```

---

## Database vs Application Processing

```
Aggregation Performance Comparison
===================================

PROBLEM: Loading data into Ruby for processing
┌──────────────────────────────────────────────┐
│ tickets = Ticket.where(branch: branch).all  │ Loads ALL records
│                                              │
│ tickets.group_by(&:status)                  │ Ruby iteration
│        .transform_values(&:count)           │ Ruby processing
└──────────────────────────────────────────────┘

Memory: HIGH (all records in memory)
Speed:  SLOW (Ruby iteration)


SOLUTION: Database-level aggregation
┌──────────────────────────────────────────────┐
│ Ticket.where(branch: branch)                │ Database query
│       .group(:status)                       │ Database grouping
│       .count                                │ Database counting
└──────────────────────────────────────────────┘

Memory: LOW (only results returned)
Speed:  FAST (optimized SQL)


Example Results:
                │ Ruby Processing │ SQL Aggregation │
────────────────┼─────────────────┼─────────────────┤
1,000 records   │    250ms        │      15ms       │
10,000 records  │  2,500ms        │      45ms       │
100,000 records │ 25,000ms        │     180ms       │
────────────────┴─────────────────┴─────────────────┘
```

---

## Caching + Eager Loading Strategy

```
Combined Optimization Approach
===============================

Layer 1: Database Indexes
  ↓ (Composite indexes on tickets table)
  ↓ Fast filtering and sorting
  ↓

Layer 2: Eager Loading
  ↓ (Load associations in bulk)
  ↓ Prevent N+1 queries
  ↓

Layer 3: Solid Cache
  ↓ (Cache frequently accessed data)
  ↓ Reduce repeated queries
  ↓

Layer 4: Fragment Caching
  ↓ (Cache rendered views)
  ↓ Skip rendering entirely
  ↓

RESULT: Sub-100ms response times


Example: Queue Position Calculation
────────────────────────────────────

First Request:
  [Index] → [Eager Load] → [Calculate] → [Cache] → Response
  Time: 80ms

Subsequent Requests (within 30s):
  [Index] → [Cache Hit] → Response
  Time: 5ms

Cache Invalidation:
  Status Change → Clear Cache → Next request recalculates
```

---

## Model Scope Inheritance

```
Ticket Model Scopes - Composition Pattern
==========================================

Base Scope:
  Ticket.all
     │
     ├─ .waiting              (status filter)
     │   │
     │   ├─ .by_priority      (ordering)
     │   │   │
     │   │   └─ .for_display  (+ eager loading)
     │   │
     │   └─ .for_dashboard    (+ comprehensive eager loading)
     │
     └─ .today                (date filter)
         │
         └─ .for_analytics    (+ minimal eager loading)


Usage Examples:
---------------

# Queue Display
Ticket.for_display
# ≡ Ticket.includes(:customer, :services).waiting.by_priority

# Manager Dashboard
Ticket.for_dashboard.waiting
# ≡ Ticket.includes(:customer, :branch, :services,
#                   ticket_services: [:service, :manager])
#         .waiting

# Daily Report
Ticket.for_analytics.today
# ≡ Ticket.includes(:branch, :customer,
#                   ticket_services: :service)
#         .where(created_at: Time.current.all_day)
```

---

## Testing Strategy Diagram

```
N+1 Testing Pyramid
===================

                    ▲
                   ╱ ╲
                  ╱   ╲
                 ╱ E2E ╲              - Full request tests
                ╱ Tests ╲             - Real browser interaction
               ╱─────────╲            - Slowest, most comprehensive
              ╱           ╲
             ╱ Controller  ╲          - Request specs
            ╱    Tests      ╲         - Query count assertions
           ╱───────────────── ╲       - Medium speed
          ╱                   ╲
         ╱   Performance       ╲     - Isolated query tests
        ╱    Tests (N+1)        ╲    - Fast, focused
       ╱─────────────────────────╲   - Run frequently
      ╱                           ╲
     ╱     Unit Tests (Models)     ╲ - Scope tests
    ╱                               ╲- Association tests
   ╱─────────────────────────────────╲- Fastest


Test Coverage:
--------------
✓ Unit:        Test individual scopes and methods
✓ Performance: Verify query counts with assert_queries
✓ Controller:  Test eager loading in actions
✓ Integration: Verify real-world scenarios
```

---

## Decision Tree

```
Should I Use Eager Loading?
===========================

                    START
                      │
                      ▼
         ┌────────────────────────┐
         │ Will you access        │
         │ associations?          │
         └───────┬────────────────┘
                 │
         ┌───────┴───────┐
         │               │
        YES             NO
         │               │
         ▼               ▼
    ┌─────────┐    ┌─────────┐
    │Use eager│    │Use plain│
    │loading  │    │query    │
    └────┬────┘    └─────────┘
         │
         ▼
    ┌──────────────────────┐
    │ In a loop/           │
    │ collection?          │
    └───────┬──────────────┘
            │
    ┌───────┴────────┐
    │                │
   YES              NO
    │                │
    ▼                ▼
┌─────────┐   ┌──────────────┐
│CRITICAL │   │ Eager load   │
│Use      │   │ optional but │
│includes │   │ recommended  │
└─────────┘   └──────────────┘
    │
    ▼
┌──────────────────────┐
│ Need to filter on    │
│ association?         │
└───────┬──────────────┘
        │
┌───────┴────────┐
│                │
YES              NO
│                │
▼                ▼
┌──────────┐  ┌─────────┐
│Use       │  │Use      │
│eager_load│  │includes │
│or joins  │  │(default)│
└──────────┘  └─────────┘
```

---

**Last Updated:** January 26, 2026
**Part of:** Performance Optimization Documentation Suite
**See Also:**
- PERFORMANCE-EagerLoading.md
- PERFORMANCE-QuickReference.md
- OPTIMIZATION-PositionInQueue.md
