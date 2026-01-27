class TicketsController < ApplicationController
  before_action :set_branch

  def new
    @ticket = Ticket.new
    @services = @branch.active_services.order(:name)
  end

  def create
    @customer = find_or_create_customer
    @ticket = @branch.tickets.build(ticket_params.merge(customer: @customer))

    if @ticket.save
      create_ticket_services
      redirect_to branch_ticket_path(@branch, @ticket),
                  notice: t('flash.ticket_created')
    else
      @services = @branch.active_services.order(:name)
      render :new, status: :unprocessable_entity
    end
  end

  def show
    # Eager load associations to avoid N+1 queries
    @ticket = @branch.tickets
                     .includes(:customer, :services, ticket_services: :manager)
                     .find(params[:id])
  end

  private

  def set_branch
    @branch = Branch.find(params[:branch_id])
  end

  def ticket_params
    params.require(:ticket).permit(:is_priority, :priority_reason)
  end

  def customer_params
    params.require(:customer).permit(:iin, :name, :phone)
  end

  def service_ids
    params[:service_ids] || []
  end

  def find_or_create_customer
    Customer.find_or_initialize_by(iin: customer_params[:iin]).tap do |customer|
      customer.update(customer_params)
    end
  end

  def create_ticket_services
    service_ids.each_with_index do |service_id, index|
      @ticket.ticket_services.create!(
        service_id: service_id,
        position: index + 1
      )
    end
  end
end
