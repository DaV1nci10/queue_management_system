class Branch < ApplicationRecord
  has_many :branch_services, dependent: :destroy
  has_many :services, through: :branch_services
  has_many :managers, dependent: :destroy
  has_many :tickets, dependent: :destroy

  validates :name, presence: true
  validates :code, presence: true, uniqueness: true

  scope :active, -> { where(active: true) }
  scope :premium, -> { where(is_premium: true) }

  def active_services
    services.where(branch_services: { active: true }, active: true)
  end
end
