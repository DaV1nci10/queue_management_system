# frozen_string_literal: true

# CORS Configuration for Queue Management System
# This configuration handles Cross-Origin Resource Sharing for:
# 1. CRM iframe embedding (manager interface)
# 2. Customer web app (QR code access)
# 3. API endpoints for external integrations

Rails.application.config.middleware.insert_before 0, Rack::Cors do
  # CRM Integration - Manager Interface Embedded in Iframe
  allow do
    # CRM domains that can embed the manager interface
    origins(*ENV.fetch('CRM_ALLOWED_ORIGINS', 'https://crm.berekebank.kz').split(','))

    resource '/managers/*',
             headers: :any,
             methods: [:get, :post, :put, :patch, :delete, :options],
             credentials: true,
             max_age: 600 # Cache preflight for 10 minutes

    resource '/api/managers/*',
             headers: :any,
             methods: [:get, :post, :put, :patch, :delete, :options],
             credentials: true,
             max_age: 600
  end

  # Customer Web App - QR Code Access (Public)
  allow do
    # Allow public access from any origin for customer ticket generation
    # This is needed because customers scan QR codes from their personal devices
    origins '*'

    resource '/branches/*/tickets/new',
             headers: :any,
             methods: [:get],
             credentials: false

    resource '/branches/*/tickets',
             headers: :any,
             methods: [:post],
             credentials: false

    resource '/tickets/*',
             headers: :any,
             methods: [:get],
             credentials: false
  end

  # Action Cable - WebSocket Connections
  allow do
    origins(*ENV.fetch('WEBSOCKET_ALLOWED_ORIGINS', 'https://crm.berekebank.kz,https://suo.berekebank.kz').split(','))

    resource '/cable',
             headers: :any,
             methods: [:get, :post, :options],
             credentials: true
  end

  # Analytics/Grafana Integration
  allow do
    origins(*ENV.fetch('GRAFANA_ALLOWED_ORIGINS', 'https://grafana.berekebank.kz').split(','))

    resource '/metrics',
             headers: :any,
             methods: [:get],
             credentials: false

    resource '/api/analytics/*',
             headers: :any,
             methods: [:get],
             credentials: false
  end

  # Development/Staging - More permissive
  if Rails.env.development? || Rails.env.test?
    allow do
      origins 'http://localhost:3000',
              'http://127.0.0.1:3000',
              'http://localhost:3001', # Separate CRM dev server
              'http://127.0.0.1:3001'

      resource '*',
               headers: :any,
               methods: :any,
               credentials: true
    end
  end
end

# Log CORS configuration on startup
Rails.application.config.after_initialize do
  Rails.logger.info "[CORS] Configuration loaded:"
  Rails.logger.info "  CRM Origins: #{ENV.fetch('CRM_ALLOWED_ORIGINS', 'https://crm.berekebank.kz')}"
  Rails.logger.info "  WebSocket Origins: #{ENV.fetch('WEBSOCKET_ALLOWED_ORIGINS', 'https://crm.berekebank.kz,https://suo.berekebank.kz')}"
  Rails.logger.info "  Grafana Origins: #{ENV.fetch('GRAFANA_ALLOWED_ORIGINS', 'https://grafana.berekebank.kz')}"
  Rails.logger.info "  Environment: #{Rails.env}"
end
