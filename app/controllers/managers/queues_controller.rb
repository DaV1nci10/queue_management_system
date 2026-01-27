module Managers
  class QueuesController < BaseController
    layout 'manager'

    def show
      @branch = current_manager.branch
      @waiting_tickets = @branch.tickets
                                .waiting
                                .includes(:customer, :services)
                                .by_priority
      @current_ticket_service = current_manager.current_ticket_service
    end

    def call_next
      @branch = current_manager.branch

      # Eager load associations for display after calling
      @ticket = @branch.tickets
                       .includes(:customer, ticket_services: :service)
                       .waiting
                       .by_priority
                       .first

      if @ticket
        @ticket.call!
        @ticket_service = @ticket.current_service
        @ticket_service&.start!(current_manager)

        respond_to do |format|
          format.html { redirect_to managers_queue_path }
          format.turbo_stream
        end
      else
        redirect_to managers_queue_path, alert: t('manager.queue.no_customers')
      end
    end
  end
end
