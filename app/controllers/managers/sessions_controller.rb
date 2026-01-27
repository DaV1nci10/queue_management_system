module Managers
  class SessionsController < ApplicationController
    layout 'manager'

    def new
      redirect_to managers_queue_path if current_manager
    end

    def create
      manager = Manager.active.find_by(email: params[:email]&.downcase)

      if manager
        session[:manager_id] = manager.id
        redirect_to managers_queue_path
      else
        flash.now[:alert] = t('manager.session.invalid')
        render :new, status: :unprocessable_entity
      end
    end

    def destroy
      session.delete(:manager_id)
      redirect_to new_managers_session_path
    end

    private

    def current_manager
      @current_manager ||= Manager.find_by(id: session[:manager_id])
    end
  end
end
