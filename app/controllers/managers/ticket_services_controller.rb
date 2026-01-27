module Managers
  class TicketServicesController < BaseController
    layout 'manager'

    before_action :set_ticket_service

    def start
      @ticket_service.start!(current_manager)

      respond_to do |format|
        format.html { redirect_to managers_queue_path }
        format.turbo_stream
      end
    end

    def complete
      result = params[:result] || 'success'
      @ticket_service.complete!(result)
      @ticket_service.ticket.complete!(result)

      respond_to do |format|
        format.html do
          redirect_to managers_queue_path, notice: t('flash.service_completed')
        end
        format.turbo_stream
      end
    end

    private

    def set_ticket_service
      # Eager load associations to avoid N+1 queries in views
      @ticket_service = TicketService.includes(
        :service,
        :manager,
        ticket: [:customer, :services]
      ).find(params[:id])
    end
  end
end
