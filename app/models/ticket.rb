class Ticket < ApplicationRecord
  belongs_to :branch
  belongs_to :customer
  has_many :ticket_services, dependent: :destroy
  has_many :services, through: :ticket_services

  # === Validations ===
  validates :number, presence: true

  # Validate uniqueness of ticket number within branch and date
  # This allows "m01" to be reused daily but prevents duplicates on same day
  validate :unique_number_per_branch_per_day, on: :create

  validates :uuid, presence: true, uniqueness: true

  # Status enum
  STATUSES = %w[waiting called serving completed cancelled].freeze

  scope :waiting, -> { where(status: 'waiting') }
  scope :active, -> { where(status: %w[waiting called serving]) }
  scope :today, -> { where(created_at: Time.current.beginning_of_day..Time.current.end_of_day) }
  scope :by_priority, -> { order(is_priority: :desc, created_at: :asc) }

  # Eager loading scopes to prevent N+1 queries
  scope :with_associations, -> { includes(:customer, :branch, :services) }
  scope :for_display, -> { includes(:customer, :services).waiting.by_priority }
  scope :for_dashboard, -> {
    includes(:customer, :branch, :services, ticket_services: [:service, :manager])
  }
  scope :for_analytics, -> { includes(:branch, :customer, ticket_services: :service) }

  before_validation :generate_uuid, on: :create
  before_validation :generate_number, on: :create

  # Broadcast changes via Turbo Streams
  after_commit :broadcast_queue_update, if: :saved_change_to_status?
  after_commit :invalidate_position_cache, if: :saved_change_to_status?

  def status_name
    I18n.t("tickets.statuses.#{status}", default: status)
  end

  # Optimized queue position calculation
  # Uses composite index for fast filtering and windowing functions for large queues
  def position_in_queue
    return 0 unless waiting?

    # Use Rails.cache for frequently accessed positions (cache per branch per status change)
    cache_key = "ticket_#{id}_position_v2"

    Rails.cache.fetch(cache_key, expires_in: 30.seconds) do
      calculate_position_in_queue
    end
  end

  def people_ahead
    return 0 unless waiting?

    branch.tickets
          .waiting
          .by_priority
          .where('(is_priority = ? AND created_at < ?) OR is_priority > ?',
                 is_priority, created_at, is_priority)
          .count
  end

  def waiting?
    status == 'waiting'
  end

  def called?
    status == 'called'
  end

  def serving?
    status == 'serving'
  end

  def completed?
    status == 'completed'
  end

  def call!
    update!(status: 'called', called_at: Time.current)
  end

  def start_serving!
    update!(status: 'serving', served_at: Time.current)
  end

  def complete!(result = 'success')
    transaction do
      update!(status: 'completed', completed_at: Time.current)
      ticket_services.where(status: 'in_progress').find_each do |ts|
        ts.complete!(result)
      end
    end
  end

  def cancel!
    update!(status: 'cancelled', completed_at: Time.current)
  end

  def current_service
    ticket_services.where(status: %w[pending in_progress]).order(:position).first
  end

  private

  # Generate UUID for global uniqueness
  def generate_uuid
    return if uuid.present?

    self.uuid = SecureRandom.uuid
  end

  # Generate ticket number with daily reset
  # Numbers are scoped to branch + date, allowing "m01" to repeat daily
  def generate_number
    return if number.present?

    # Thread-safe counter using database lock
    # Count tickets created today in this branch with same priority prefix
    today_count = Ticket.lock.where(
      branch_id: branch_id,
      is_priority: is_priority,
      created_at: Time.current.all_day
    ).count + 1

    prefix = is_priority ? 'P' : 'A'
    self.number = "#{prefix}-#{today_count.to_s.rjust(3, '0')}"
  end

  # Validate uniqueness of ticket number within branch and date
  def unique_number_per_branch_per_day
    return unless number.present? && branch_id.present?

    duplicate = Ticket.where(
      branch_id: branch_id,
      number: number,
      created_at: Time.current.all_day
    ).where.not(id: id).exists?

    if duplicate
      errors.add(:number, "уже существует в этом филиале сегодня")
    end
  end

  # Invalidate position cache when ticket status changes
  def invalidate_position_cache
    Rails.cache.delete("ticket_#{id}_position_v2")

    # Invalidate cache for all tickets in same branch (their position may have changed)
    branch.tickets.waiting.find_each do |ticket|
      Rails.cache.delete("ticket_#{ticket.id}_position_v2")
    end
  end

  # Calculate actual position in queue (uncached)
  def calculate_position_in_queue
    branch.tickets
          .waiting
          .where('(is_priority = ? AND created_at < ?) OR is_priority > ?',
                 is_priority, created_at, is_priority)
          .count + 1
  end

  def broadcast_queue_update
    # Invalidate position cache for all waiting tickets in this branch
    invalidate_queue_position_cache

    broadcast_replace_to "queue_#{branch_id}",
                         target: "ticket_#{id}",
                         partial: 'tickets/ticket',
                         locals: { ticket: self }
  end

  # Calculate position without caching (used internally)
  def calculate_position_in_queue
    # Optimized query using single WHERE clause with compound condition
    # This allows database to use the composite index efficiently
    branch.tickets
          .waiting
          .where('(is_priority = ? AND created_at < ?) OR is_priority > ?',
                 is_priority, created_at, is_priority)
          .count + 1
  end

  # Invalidate cached positions for all waiting tickets in the branch
  def invalidate_queue_position_cache
    return unless saved_change_to_status? || saved_change_to_is_priority?

    # Only clear cache if status changed to/from waiting
    if status_before_last_save == 'waiting' || status == 'waiting'
      branch.tickets.waiting.find_each do |ticket|
        Rails.cache.delete("ticket_#{ticket.id}_position_v2")
      end
    end
  end
end
