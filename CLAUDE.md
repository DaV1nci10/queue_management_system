# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

Queue Management System (СУО) for Bereke Bank - a Rails 8.1.2 application replacing the legacy Qmatic system. The system handles queue registration via QR/web, CRM integration for managers, appointment booking, and real-time monitoring dashboards.

See `docs/PRD - Queue Management System.md` for full requirements and `docs/BRD - Разработка СУО.md` for business context.

## Commands

```bash
# Setup
bin/setup                    # Install deps, prepare DB, start server
bin/setup --skip-server      # Setup without starting server
bin/setup --reset            # Full reset including DB

# Development
bin/dev                      # Start development server
bin/rails server             # Alternative server start
bin/rails console            # Rails console

# Database
bin/rails db:prepare         # Create and migrate
bin/rails db:migrate         # Run migrations
bin/rails db:seed            # Seed data

# Testing
bin/rails test               # Run all tests
bin/rails test test/models   # Run model tests only
bin/rails test test/models/user_test.rb              # Single file
bin/rails test test/models/user_test.rb:10           # Single test by line
bin/rails test:system        # System tests (Capybara + Selenium)

# Code Quality
bin/rubocop                  # Lint with RuboCop (Rails Omakase style)
bin/rubocop -a               # Auto-fix offenses
bin/brakeman                 # Security static analysis
bundle exec bundler-audit    # Audit gems for vulnerabilities
```

## Architecture

### Technology Stack
- **Rails 8.1.2** with Ruby 3.4.8
- **SQLite3** - single database for Phase 1
- **Solid Queue** - background jobs (no Redis)
- **Solid Cache** - database-backed caching
- **Solid Cable** - WebSocket via database
- **Hotwire** (Turbo + Stimulus) - reactive UI without heavy JS
- **Propshaft** - asset pipeline
- **Importmap** - JS modules without bundler

### Multi-Database (Production)
Production uses separate SQLite databases:
- `storage/production.sqlite3` - primary
- `storage/production_cache.sqlite3` - Solid Cache
- `storage/production_queue.sqlite3` - Solid Queue
- `storage/production_cable.sqlite3` - Solid Cable

### Planned Domain Models
```
Branch → has_many :services (through :branch_services)
       → has_many :managers
       → has_many :tickets
       → has_many :appointments

Service → has_many :branches, :managers, :ticket_services

Manager → belongs_to :branch
        → has_many :services (through :manager_services)
        → has_many :ticket_services

Customer → identified by IIN (unique)
         → has_many :tickets, :appointments

Ticket → belongs_to :branch, :customer
       → has_many :ticket_services
       → statuses: waiting, called, serving, completed, cancelled

Appointment → belongs_to :branch, :service, :customer
            → 15-minute buffer rule for slot blocking
```

### Key Integration Points
- **CRM Widget**: Embedded via iframe/microfrontend for manager queue operations
- **SMS Gateway**: No-show notifications via Solid Queue jobs
- **Action Cable**: Real-time queue updates to customer displays

## Development Guidelines

### Stack Preferences
- Minimize JavaScript - prefer Turbo Streams for reactivity
- Use Solid Queue for async tasks (external API calls, SMS)
- Use Solid Cache for frequently accessed views/partials
- Use Solid Cable for WebSocket features

### Code Style
- RuboCop with `rubocop-rails-omakase` style guide
- Single quotes unless interpolation needed
- Descriptive method names (`user_signed_in?`, `calculate_total`)
- Service objects for complex business logic
- Concerns for shared model/controller behavior

### Performance
- **Eager Loading**: Always use `includes` to avoid N+1 queries (see `docs/PERFORMANCE-EagerLoading.md`)
- **Database Indexes**: Add indexes for foreign keys and frequently queried columns
- **Caching**: Use Solid Cache for position calculations and frequently accessed data (see `docs/OPTIMIZATION-PositionInQueue.md`)
- **Fragment Caching**: Use Russian Doll caching patterns for views
- **Query Optimization**: Use database-level aggregations instead of loading records into memory

**Required Reading:**
- `docs/PERFORMANCE-EagerLoading.md` - N+1 prevention patterns and examples
- `docs/OPTIMIZATION-PositionInQueue.md` - Queue position caching strategy

### Localization
- Rails I18n with Russian (ru) and Kazakh (kk) locales required
- Customer-facing UI must be fully localized
- Admin/manager interfaces in Russian

## Deployment

Docker-based deployment via Kamal. See `config/deploy.yml` and `.kamal/` directory.

```bash
kamal setup              # First-time deployment
kamal deploy             # Deploy updates
kamal app logs           # View logs
```
