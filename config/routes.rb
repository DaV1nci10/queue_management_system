Rails.application.routes.draw do
  # Health check
  get 'up' => 'rails/health#show', as: :rails_health_check

  # Customer-facing web UI with locale
  scope '(:locale)', locale: /ru|kk/ do
    root 'branches#index'

    resources :branches, only: [:index, :show] do
      resources :tickets, only: [:new, :create, :show]
    end
  end

  # Manager widget (embeddable in CRM)
  namespace :managers do
    resource :session, only: [:new, :create, :destroy]
    get 'queue', to: 'queues#show'
    post 'queue/call_next', to: 'queues#call_next'

    resources :ticket_services, only: [] do
      member do
        post :start
        post :complete
      end
    end
  end
end
