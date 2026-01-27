class ManagerService < ApplicationRecord
  belongs_to :manager
  belongs_to :service

  validates :manager_id, uniqueness: { scope: :service_id }
end
