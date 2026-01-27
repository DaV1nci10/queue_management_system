class Manager < ApplicationRecord
  belongs_to :branch
  has_many :manager_services, dependent: :destroy
  has_many :services, through: :manager_services
  has_many :ticket_services

  validates :name, presence: true
  validates :email, presence: true, uniqueness: true,
                    format: { with: URI::MailTo::EMAIL_REGEXP }

  scope :active, -> { where(active: true) }

  # Eager loading scopes to prevent N+1 queries
  scope :with_associations, -> { includes(:branch, :services) }
  scope :for_dashboard, -> {
    includes(:branch, :services, ticket_services: { ticket: [:customer, :services] }).active
  }

  # Manager roles
  ROLES = %w[mp mkp mk km].freeze

  def current_ticket_service
    # Eager load ticket and customer for display
    ticket_services.includes(ticket: [:customer, :services])
                   .where(status: 'in_progress')
                   .where(tickets: { status: 'serving' })
                   .first
  end

  def serving?
    current_ticket_service.present?
  end
end
