// Stimulus controller for secure CRM integration via iframe postMessage API
// Handles communication between Queue Management System and CRM

import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = {
    crmOrigin: String,  // Allowed CRM origin (e.g., "https://crm.berekebank.kz")
    enabled: Boolean    // Whether CRM integration is enabled
  }

  connect() {
    if (!this.enabledValue) {
      console.log("[CRM Integration] Disabled in current environment")
      return
    }

    // Set default CRM origin if not provided
    if (!this.hasCrmOriginValue) {
      this.crmOriginValue = this.getDefaultCrmOrigin()
    }

    console.log(`[CRM Integration] Connected, origin: ${this.crmOriginValue}`)

    // Listen for messages from CRM
    window.addEventListener("message", this.handleMessage.bind(this))

    // Notify CRM that Queue Management System is ready
    this.sendReady()
  }

  disconnect() {
    window.removeEventListener("message", this.handleMessage.bind(this))
    console.log("[CRM Integration] Disconnected")
  }

  // Handle incoming messages from CRM
  handleMessage(event) {
    // SECURITY: Verify message origin
    if (!this.isAllowedOrigin(event.origin)) {
      console.warn(`[CRM Integration] Blocked message from unauthorized origin: ${event.origin}`)
      return
    }

    // Validate message structure
    if (!event.data || typeof event.data !== 'object') {
      console.warn("[CRM Integration] Invalid message format")
      return
    }

    const { type, payload } = event.data

    console.log(`[CRM Integration] Received: ${type}`, payload)

    // Route message to appropriate handler
    switch (type) {
      case 'manager_login':
        this.handleManagerLogin(payload)
        break
      case 'customer_lookup':
        this.handleCustomerLookup(payload)
        break
      case 'close_ticket':
        this.handleCloseTicket(payload)
        break
      default:
        console.warn(`[CRM Integration] Unknown message type: ${type}`)
    }
  }

  // Send message to CRM parent window
  sendMessage(type, payload = {}) {
    if (!this.enabledValue) return

    // SECURITY: Only send to verified origin
    const message = { type, payload, timestamp: Date.now() }

    if (window.parent && window.parent !== window) {
      window.parent.postMessage(message, this.crmOriginValue)
      console.log(`[CRM Integration] Sent: ${type}`, payload)
    } else {
      console.warn("[CRM Integration] Not in iframe context")
    }
  }

  // Notify CRM that Queue Management System is ready
  sendReady() {
    this.sendMessage('suo_ready', {
      version: '1.0',
      features: ['ticket_management', 'queue_display', 'customer_lookup']
    })
  }

  // Open customer card in CRM
  openCustomerCard(iin) {
    this.sendMessage('open_customer_card', { iin })
  }

  // Update ticket status in CRM
  updateTicketStatus(ticketId, status) {
    this.sendMessage('ticket_status_update', {
      ticket_id: ticketId,
      status: status
    })
  }

  // Notify CRM when ticket is called
  ticketCalled(ticketNumber, customerIin, windowNumber) {
    this.sendMessage('ticket_called', {
      ticket_number: ticketNumber,
      customer_iin: customerIin,
      window_number: windowNumber
    })
  }

  // Notify CRM when ticket is completed
  ticketCompleted(ticketId, actualServiceId, result) {
    this.sendMessage('ticket_completed', {
      ticket_id: ticketId,
      actual_service_id: actualServiceId,
      result: result
    })
  }

  // Handler: Manager login from CRM
  handleManagerLogin(payload) {
    const { email, token } = payload

    if (!email || !token) {
      console.error("[CRM Integration] Invalid manager login payload")
      return
    }

    // Trigger manager login flow (implement in Rails controller)
    window.location.href = `/managers/session/external?email=${encodeURIComponent(email)}&token=${token}`
  }

  // Handler: Customer lookup from CRM
  handleCustomerLookup(payload) {
    const { iin } = payload

    if (!iin) {
      console.error("[CRM Integration] Invalid customer lookup payload")
      return
    }

    // Redirect to customer ticket creation
    window.location.href = `/customers/${iin}/tickets/new`
  }

  // Handler: Close ticket from CRM
  handleCloseTicket(payload) {
    const { ticketId } = payload

    if (!ticketId) {
      console.error("[CRM Integration] Invalid close ticket payload")
      return
    }

    // Close the ticket (implement via Turbo Stream)
    fetch(`/managers/tickets/${ticketId}/close`, {
      method: 'POST',
      headers: {
        'X-CSRF-Token': this.getCsrfToken(),
        'Content-Type': 'application/json'
      }
    }).then(response => {
      if (response.ok) {
        this.sendMessage('ticket_closed', { ticket_id: ticketId })
      }
    }).catch(error => {
      console.error("[CRM Integration] Failed to close ticket:", error)
    })
  }

  // Utility: Check if origin is allowed
  isAllowedOrigin(origin) {
    // Allow all localhost origins in development
    if (this.isDevelopment() && origin.startsWith('http://localhost')) {
      return true
    }

    // Check against configured CRM origin
    return origin === this.crmOriginValue
  }

  // Utility: Get default CRM origin based on environment
  getDefaultCrmOrigin() {
    if (this.isDevelopment()) {
      return 'http://localhost:3001'  // CRM dev server
    }

    return 'https://crm.berekebank.kz'  // Production CRM
  }

  // Utility: Check if development environment
  isDevelopment() {
    return window.location.hostname === 'localhost' ||
           window.location.hostname === '127.0.0.1'
  }

  // Utility: Get CSRF token
  getCsrfToken() {
    const token = document.querySelector('meta[name="csrf-token"]')
    return token ? token.content : ''
  }

  // Public API for other controllers to trigger CRM actions
  // Usage: this.application.getControllerForElementAndIdentifier(element, 'crm-integration')
}
