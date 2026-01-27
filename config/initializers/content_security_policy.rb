# frozen_string_literal: true

# Content Security Policy (CSP) Configuration
# Defines which sources of content are allowed to be loaded
# This is critical for iframe security and XSS prevention

Rails.application.configure do
  config.content_security_policy do |policy|
    # Default source - fallback for all fetch directives
    policy.default_src :self, :https

    # Scripts - allow inline scripts for Turbo/Stimulus
    policy.script_src  :self,
                       :unsafe_inline,  # Required for Turbo inline scripts
                       :unsafe_eval,    # Required for some JS libraries (minimize usage)
                       'https://cdn.jsdelivr.net',
                       'https://unpkg.com'

    # Styles - allow inline styles for Tailwind
    policy.style_src   :self,
                       :unsafe_inline,  # Required for Tailwind inline styles
                       'https://fonts.googleapis.com'

    # Fonts
    policy.font_src    :self,
                       :https,
                       :data,
                       'https://fonts.gstatic.com'

    # Images
    policy.img_src     :self,
                       :https,
                       :data,
                       :blob

    # Connections (XHR, WebSocket, EventSource)
    policy.connect_src :self,
                       :https,
                       "ws://#{ENV.fetch('CABLE_HOST', 'localhost:3000')}",
                       "wss://#{ENV.fetch('CABLE_HOST', 'suo.berekebank.kz')}"

    # Media (audio, video)
    policy.media_src   :self, :https

    # Objects (deprecated, block for security)
    policy.object_src  :none

    # Frames - CRITICAL for iframe embedding
    # Specify which domains can embed this app in an iframe
    crm_origins = ENV.fetch('CRM_ALLOWED_ORIGINS', 'https://crm.berekebank.kz').split(',')
    policy.frame_ancestors :self, *crm_origins

    # Child frames - which domains this app can embed
    policy.frame_src   :self

    # Base URI - restricts URLs that can be used in <base> element
    policy.base_uri    :self

    # Form actions - where forms can submit to
    policy.form_action :self

    # Upgrade insecure requests (HTTP -> HTTPS)
    policy.upgrade_insecure_requests true unless Rails.env.development?

    # Block mixed content (HTTPS pages loading HTTP resources)
    policy.block_all_mixed_content unless Rails.env.development?
  end

  # Generate session nonces for inline scripts
  # This allows specific inline scripts while blocking others
  config.content_security_policy_nonce_generator = ->(request) {
    # Use session ID as nonce for consistency
    request.session.id.to_s
  }

  # Nonce directives (which CSP directives should use nonce)
  config.content_security_policy_nonce_directives = %w[script-src style-src]

  # Report CSP violations (optional, for monitoring)
  if ENV['CSP_REPORT_URI'].present?
    config.content_security_policy_report_only = Rails.env.production? ? false : true

    config.content_security_policy do |policy|
      policy.report_uri ENV['CSP_REPORT_URI']
    end
  end
end

# Log CSP configuration
Rails.application.config.after_initialize do
  Rails.logger.info "[CSP] Content Security Policy configured"
  Rails.logger.info "  Frame Ancestors: #{ENV.fetch('CRM_ALLOWED_ORIGINS', 'https://crm.berekebank.kz')}"
  Rails.logger.info "  Report Only: #{Rails.application.config.content_security_policy_report_only}"
end
