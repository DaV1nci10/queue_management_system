class BranchesController < ApplicationController
  def index
    @branches = Branch.active.order(:name)
  end

  def show
    # Eager load services to avoid N+1 queries
    @branch = Branch.includes(services: :branch_services).find(params[:id])
    @services = @branch.active_services.order(:name)
  end
end
