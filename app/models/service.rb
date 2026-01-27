class Service < ApplicationRecord
  has_many :branch_services, dependent: :destroy
  has_many :branches, through: :branch_services
  has_many :manager_services, dependent: :destroy
  has_many :managers, through: :manager_services
  has_many :ticket_services, dependent: :destroy

  validates :name, presence: true
  validates :code, presence: true, uniqueness: true

  scope :active, -> { where(active: true) }

  # Customer segments
  SEGMENTS = %w[individual sole_proprietor legal_entity premier].freeze

  def segment_name
    I18n.t("services.segments.#{segment}", default: segment)
  end
end
