# frozen_string_literal: true

class Customer < ApplicationRecord
  # === Associations ===
  has_many :tickets, dependent: :destroy
  has_many :appointments, dependent: :destroy

  # === Validations ===
  validates :iin, presence: true, uniqueness: true
  validates :iin, iin: { check_digit: true, minimum_age: 16 }

  validates :name, presence: true, if: :name_required?
  validates :phone, format: { with: /\A\+?[0-9]{10,15}\z/ }, allow_blank: true

  # === Enums ===
  enum :gender, { male: 'male', female: 'female' }, prefix: true, default: nil

  # Customer segments matching Service segments
  SEGMENTS = %w[individual sole_proprietor legal_entity premier].freeze

  # === Scopes ===
  scope :active, -> { where('last_visit_at > ?', 6.months.ago) }
  scope :premier, -> { where(segment: 'premier') }

  # Eager loading scopes to prevent N+1 queries
  scope :with_recent_tickets, -> {
    includes(tickets: [:branch, :services])
      .where('tickets.created_at > ?', 7.days.ago)
  }

  # === Callbacks ===
  before_validation :extract_birth_date_from_iin, if: :iin_changed?
  before_validation :extract_gender_from_iin, if: :iin_changed?
  after_create :log_customer_creation

  # === Instance Methods ===

  # Extract date of birth from IIN
  def extract_birth_date_from_iin
    return unless iin.present? && iin.match?(/\A\d{12}\z/)

    yy = iin[0..1].to_i
    mm = iin[2..3].to_i
    dd = iin[4..5].to_i
    century_digit = iin[6]

    century = case century_digit
              when '3', '4' then 1900
              when '5', '6' then 2000
              else return
              end

    year = century + yy

    begin
      self.birth_date = Date.new(year, mm, dd)
    rescue Date::Error
      # Invalid date - will be caught by validator
      nil
    end
  end

  # Extract gender from IIN
  def extract_gender_from_iin
    return unless iin.present? && iin[6]

    century_digit = iin[6]
    self.gender = case century_digit
                  when '3', '5' then 'male'
                  when '4', '6' then 'female'
                  end
  end

  # Calculate age
  def age
    return nil unless birth_date

    today = Date.today
    age = today.year - birth_date.year
    age -= 1 if today < birth_date + age.years
    age
  end

  # Check if customer has active ticket
  def active_ticket?(branch_id)
    tickets.where(
      branch_id: branch_id,
      status: %w[waiting called serving deferred]
    ).exists?
  end

  # Get current active ticket for branch (with associations for display)
  def current_ticket(branch_id)
    tickets.includes(:services, ticket_services: :manager)
           .where(
             branch_id: branch_id,
             status: %w[waiting called serving deferred]
           )
           .order(created_at: :desc)
           .first
  end

  # Check if premier segment
  def premier?
    segment == 'premier'
  end

  # Full display name with age
  def display_name
    return name.presence || "Клиент #{iin[0..3]}***" unless age

    name_part = name.presence || "Клиент #{iin[0..3]}***"
    "#{name_part} (#{age} #{age_word})"
  end

  private

  def name_required?
    # Name can be optional for initial ticket creation via QR
    # but should be collected during service
    false
  end

  def age_word
    return 'лет' unless age

    last_digit = age % 10
    last_two_digits = age % 100

    if (11..14).cover?(last_two_digits)
      'лет'
    elsif last_digit == 1
      'год'
    elsif (2..4).cover?(last_digit)
      'года'
    else
      'лет'
    end
  end

  def log_customer_creation
    Rails.logger.info "Customer created: IIN=#{iin[0..3]}***, Birth Date=#{birth_date}, Gender=#{gender}"
  end
end
