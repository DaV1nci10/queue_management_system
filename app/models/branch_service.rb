class BranchService < ApplicationRecord
  belongs_to :branch
  belongs_to :service

  validates :branch_id, uniqueness: { scope: :service_id }

  scope :active, -> { where(active: true) }
end
