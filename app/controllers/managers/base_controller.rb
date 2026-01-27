module Managers
  class BaseController < ApplicationController
    before_action :require_manager

    helper_method :current_manager

    private

    def current_manager
      @current_manager ||= Manager.find_by(id: session[:manager_id])
    end

    def require_manager
      unless current_manager
        redirect_to new_managers_session_path, alert: t('flash.login_required')
      end
    end
  end
end
