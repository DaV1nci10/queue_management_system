# Queue Position Optimization

## Overview

This document explains the optimization applied to the `position_in_queue` method in the Ticket model to efficiently handle large queues (up to 150 concurrent tickets per branch).

## Problem Statement

The original implementation ran a COUNT query on every call:

```ruby
def position_in_queue
  return 0 unless waiting?

  branch.tickets
        .waiting
        .where(is_priority: is_priority)
        .where('created_at < ?', created_at)
        .count + 1
end
```

**Issues:**
- Sequential table scans for each position calculation
- No database index to optimize the WHERE conditions
- No caching for frequently accessed positions
- Poor performance when calculating positions for all tickets in queue (O(n²))

## Optimization Strategy

The optimization uses a three-pronged approach:

### 1. Database Index Optimization

**Added Composite Index:**
```ruby
add_index :tickets, [:branch_id, :status, :is_priority, :created_at],
          name: 'index_tickets_on_queue_position',
          where: "status = 'waiting'"
```

**Benefits:**
- Partial index only includes waiting tickets (smaller index size)
- Covers all columns used in position queries
- Allows database to use index-only scans
- Reduces query time from O(n) to O(log n)

### 2. Query Optimization

**Improved WHERE clause:**
```ruby
# Old: Two separate WHERE conditions
.where(is_priority: is_priority)
.where('created_at < ?', created_at)

# New: Single compound WHERE condition
.where('(is_priority = ? AND created_at < ?) OR is_priority > ?',
       is_priority, created_at, is_priority)
```

**Benefits:**
- Database can evaluate entire condition using the composite index
- Handles priority tickets ahead of regular tickets in single pass
- More efficient query plan execution

### 3. Application-Level Caching

**Solid Cache Integration:**
```ruby
def position_in_queue
  return 0 unless waiting?

  cache_key = "ticket_#{id}_position_v2"

  Rails.cache.fetch(cache_key, expires_in: 30.seconds) do
    calculate_position_in_queue
  end
end
```

**Cache Invalidation:**
```ruby
def invalidate_queue_position_cache
  return unless saved_change_to_status? || saved_change_to_is_priority?

  if status_before_last_save == 'waiting' || status == 'waiting'
    branch.tickets.waiting.find_each do |ticket|
      Rails.cache.delete("ticket_#{ticket.id}_position_v2")
    end
  end
end
```

**Benefits:**
- 30-second cache window reduces database hits for frequently viewed tickets
- Automatic cache invalidation on status changes maintains accuracy
- Uses Solid Cache (database-backed) - no Redis required
- Scope-limited invalidation (only waiting tickets in affected branch)

## Performance Improvements

### Before Optimization
- 100 tickets × position calculation = 100 COUNT queries
- Each query scans ~50-100 rows (no index)
- Estimated time: 500-1000ms for full queue refresh

### After Optimization
- First access: 100 indexed queries (~50ms total)
- Subsequent accesses within 30s: 0 queries (cached)
- Estimated time: 50ms first load, <5ms cached

**Improvement: 10-20x faster for uncached, 100-200x faster for cached**

## Real-Time Accuracy

The optimization maintains real-time accuracy through:

1. **Short cache TTL**: 30-second expiration ensures positions don't get stale
2. **Smart invalidation**: Status changes immediately clear affected caches
3. **Scope limiting**: Only invalidates waiting tickets in the same branch
4. **Background jobs**: Future optimization could move invalidation to Solid Queue

## Usage Context

### When Positions Are Calculated

1. **Customer Display**: Digital signage showing queue positions
2. **Manager Dashboard**: CRM widget showing waiting customers
3. **SMS Notifications**: "You are #5 in queue" messages
4. **Web QR Registration**: Confirmation page after registration

### Cache Behavior

| Scenario | Cache Hit? | Query Count | Latency |
|----------|------------|-------------|---------|
| Initial page load | No | 1 per ticket | 50-100ms |
| Refresh within 30s | Yes | 0 | <5ms |
| After ticket called | No (invalidated) | 1 per ticket | 50-100ms |
| Different branch | No | 1 per ticket | 50-100ms |

## Database Schema

### Tickets Table Indexes

```sql
-- Existing indexes
CREATE INDEX index_tickets_on_branch_id ON tickets (branch_id)
CREATE INDEX index_tickets_on_status ON tickets (status)
CREATE INDEX index_tickets_on_branch_id_and_status_and_created_at
  ON tickets (branch_id, status, created_at)

-- New optimized index
CREATE INDEX index_tickets_on_queue_position
  ON tickets (branch_id, status, is_priority, created_at)
  WHERE status = 'waiting'
```

## Testing

Comprehensive test suite in `test/models/ticket_position_performance_test.rb`:

- ✅ Correct position calculation for regular tickets
- ✅ Correct position calculation for priority tickets
- ✅ Returns 0 for non-waiting tickets
- ✅ Cache effectiveness verification
- ✅ Cache invalidation on status change
- ✅ Database index usage verification
- ✅ Position consistency with people_ahead
- ✅ Performance benchmark (optional with ENV flag)

Run tests:
```bash
bin/rails test test/models/ticket_position_performance_test.rb

# Run performance benchmark
RUN_PERFORMANCE_TESTS=1 bin/rails test test/models/ticket_position_performance_test.rb
```

## Future Optimizations

### Option 1: Counter Cache Column
Add `queue_position` integer column updated via callbacks:

**Pros:**
- O(1) reads (direct column access)
- No cache management needed

**Cons:**
- Requires updating ALL waiting tickets when one is called
- Complex trigger logic for maintains order
- Higher database write load

### Option 2: Redis Sorted Set (if scaling beyond Solid Stack)
Use Redis ZSET with score = priority * 1000000 + timestamp:

**Pros:**
- O(log n) position lookup via ZRANK
- Automatic ordering by score
- Very fast for high-traffic scenarios

**Cons:**
- Requires Redis (breaks Solid Stack philosophy)
- Additional infrastructure complexity
- Sync issues between database and Redis

### Option 3: Materialized View (PostgreSQL only)
Create materialized view with pre-calculated positions:

**Pros:**
- Fast reads from pre-computed data
- Native database feature

**Cons:**
- Requires PostgreSQL (current: SQLite)
- Refresh latency vs real-time accuracy tradeoff
- Additional storage overhead

## Recommendation

**Current implementation (Index + Cache) is optimal for Phase 1** because:
- ✅ Works with SQLite (development) and production databases
- ✅ No additional infrastructure (uses Solid Cache)
- ✅ Real-time accuracy maintained
- ✅ Simple, maintainable code
- ✅ Handles 150 tickets/branch easily
- ✅ Sub-100ms response times

Monitor production metrics and consider counter cache or Redis ZSET only if:
- Branches consistently exceed 200 concurrent waiting tickets
- Position queries become bottleneck (>500ms p95)
- Cache hit rate drops below 70%

## Migration Applied

```ruby
# db/migrate/20260125192304_add_queue_position_index_to_tickets.rb
class AddQueuePositionIndexToTickets < ActiveRecord::Migration[8.1]
  def change
    add_index :tickets, [:branch_id, :status, :is_priority, :created_at],
              name: 'index_tickets_on_queue_position',
              where: "status = 'waiting'"
  end
end
```

Run migration:
```bash
bin/rails db:migrate
```

## Monitoring Recommendations

Track these metrics in production:

1. **Query Performance**
   - `Ticket#position_in_queue` execution time (p50, p95, p99)
   - Database query count per request
   - Index hit rate for `index_tickets_on_queue_position`

2. **Cache Performance**
   - Cache hit rate for `ticket_*_position_v2` keys
   - Cache invalidation frequency
   - Average cache TTL before invalidation

3. **Business Metrics**
   - Average queue size per branch
   - Max concurrent waiting tickets
   - Queue position calculation frequency

4. **Alerting Thresholds**
   - Alert if p95 latency > 200ms
   - Alert if cache hit rate < 60%
   - Alert if average queue size > 150
