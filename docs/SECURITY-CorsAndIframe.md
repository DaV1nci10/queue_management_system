# CORS and Iframe Security Configuration

## Overview

This document describes the Cross-Origin Resource Sharing (CORS) and iframe security configuration for the Queue Management System. The system must:

1. Allow CRM to embed the manager interface in an iframe
2. Allow public access to customer ticket generation (QR codes)
3. Prevent XSS attacks and clickjacking
4. Secure WebSocket (Action Cable) connections
5. Enable Grafana metrics integration

---

## Table of Contents

1. [CORS Configuration](#cors-configuration)
2. [Content Security Policy (CSP)](#content-security-policy-csp)
3. [Iframe Integration](#iframe-integration)
4. [PostMessage API](#postmessage-api)
5. [Environment Configuration](#environment-configuration)
6. [Security Best Practices](#security-best-practices)
7. [Troubleshooting](#troubleshooting)

---

## CORS Configuration

### File: `config/initializers/cors.rb`

The CORS middleware is configured using the `rack-cors` gem.

### 1. CRM Integration (Manager Interface)

**Purpose:** Allow CRM to make authenticated requests to manager endpoints.

```ruby
allow do
  origins ENV.fetch('CRM_ALLOWED_ORIGINS', 'https://crm.berekebank.kz').split(',')

  resource '/managers/*',
           headers: :any,
           methods: [:get, :post, :put, :patch, :delete, :options],
           credentials: true,
           max_age: 600  # Cache preflight for 10 minutes
end
```

**Configuration:**
- **Origins:** Set via `CRM_ALLOWED_ORIGINS` environment variable
- **Credentials:** Enabled (allows cookies/sessions)
- **Methods:** All standard HTTP methods
- **Preflight Cache:** 10 minutes to reduce OPTIONS requests

### 2. Customer Web App (Public Access)

**Purpose:** Allow customers from any device to access ticket generation.

```ruby
allow do
  origins '*'  # Public access from any origin

  resource '/branches/*/tickets/new',
           headers: :any,
           methods: [:get],
           credentials: false  # No authentication needed
end
```

**Configuration:**
- **Origins:** Wildcard `*` (public access)
- **Credentials:** Disabled (stateless, no cookies)
- **Methods:** Read-only (GET/POST for ticket creation)

### 3. WebSocket Connections (Action Cable)

**Purpose:** Real-time updates for queue position and manager dashboard.

```ruby
allow do
  origins ENV.fetch('WEBSOCKET_ALLOWED_ORIGINS', '...').split(',')

  resource '/cable',
           headers: :any,
           methods: [:get, :post, :options],
           credentials: true
end
```

**Configuration:**
- **Origins:** Set via `WEBSOCKET_ALLOWED_ORIGINS`
- **Credentials:** Enabled (WebSocket needs session)
- **Upgrade:** Allows HTTP → WebSocket upgrade

### 4. Grafana Analytics

**Purpose:** Export metrics for analytics dashboards.

```ruby
allow do
  origins ENV.fetch('GRAFANA_ALLOWED_ORIGINS', 'https://grafana.berekebank.kz').split(',')

  resource '/metrics',
           headers: :any,
           methods: [:get],
           credentials: false  # No authentication for Prometheus metrics
end
```

### 5. Development/Test Environments

**Purpose:** More permissive CORS for local development.

```ruby
if Rails.env.development? || Rails.env.test?
  allow do
    origins 'http://localhost:3000',
            'http://localhost:3001'  # Separate CRM dev server

    resource '*',
             headers: :any,
             methods: :any,
             credentials: true
  end
end
```

---

## Content Security Policy (CSP)

### File: `config/initializers/content_security_policy.rb`

CSP controls which resources can be loaded by the browser.

### Key Directives

#### 1. Frame Ancestors (Iframe Embedding)

**CRITICAL:** Controls which domains can embed this app in an iframe.

```ruby
crm_origins = ENV.fetch('CRM_ALLOWED_ORIGINS', 'https://crm.berekebank.kz').split(',')
policy.frame_ancestors :self, *crm_origins
```

**Effect:**
- ✅ Allows CRM (e.g., `https://crm.berekebank.kz`) to embed manager interface
- ✅ Allows embedding on the same domain (`:self`)
- ❌ Blocks all other domains from embedding (prevents clickjacking)

#### 2. Script Sources

```ruby
policy.script_src :self,
                  :unsafe_inline,  # Required for Turbo
                  :unsafe_eval,    # Minimize usage
                  'https://cdn.jsdelivr.net'
```

**Trade-offs:**
- `unsafe-inline` required for Hotwire/Turbo inline scripts
- `unsafe-eval` minimized, only if absolutely necessary
- Consider using nonces for better security

#### 3. Connection Sources

```ruby
policy.connect_src :self,
                   :https,
                   "ws://#{ENV['CABLE_HOST']}",
                   "wss://#{ENV['CABLE_HOST']}"
```

**Effect:**
- Allows WebSocket connections to configured Action Cable host
- Allows HTTPS XHR/fetch requests
- Blocks mixed content (HTTPS page → HTTP request)

### CSP Nonces

**Purpose:** Allow specific inline scripts while blocking others.

```ruby
config.content_security_policy_nonce_generator = ->(request) {
  request.session.id.to_s
}
config.content_security_policy_nonce_directives = %w[script-src style-src]
```

**Usage in views:**

```erb
<%= javascript_tag nonce: true do %>
  // This script is allowed because it has the session nonce
  console.log('Allowed inline script');
<% end %>
```

### CSP Reporting

**Purpose:** Monitor CSP violations in production.

```ruby
if ENV['CSP_REPORT_URI'].present?
  policy.report_uri ENV['CSP_REPORT_URI']
end
```

**Setup:**
1. Set `CSP_REPORT_URI` to your monitoring endpoint
2. Violations will be POSTed as JSON
3. Analyze reports to identify issues

---

## Iframe Integration

### Manager Interface Embedding

The CRM embeds the manager interface as an iframe:

```html
<!-- In CRM application -->
<iframe
  src="https://suo.berekebank.kz/managers/dashboard"
  width="100%"
  height="800px"
  sandbox="allow-same-origin allow-scripts allow-forms"
  allow="clipboard-write; microphone; camera"
></iframe>
```

**Sandbox Attributes:**
- `allow-same-origin`: Required for cookies/sessions
- `allow-scripts`: Required for JavaScript
- `allow-forms`: Required for form submissions
- `allow-popups` (optional): For opening customer details in new window

**Feature Policy:**
- `clipboard-write`: For copying ticket numbers
- `microphone/camera` (optional): For future voice/video features

### Customer Ticket Display

Customers view their ticket in full-page mode (not iframe):

```
https://suo.berekebank.kz/tickets/{uuid}
```

**No iframe sandboxing needed** because it's full-page access.

---

## PostMessage API

### File: `app/javascript/controllers/crm_integration_controller.js`

Secure communication between Queue Management System (iframe) and CRM (parent).

### Architecture

```
┌─────────────────────────────────────────┐
│         CRM (Parent Window)             │
│  Origin: https://crm.berekebank.kz      │
│                                          │
│  ┌────────────────────────────────────┐ │
│  │   Iframe: Queue Management System  │ │
│  │   Origin: https://suo.berekebank.kz│ │
│  │                                     │ │
│  │   Stimulus Controller:              │ │
│  │   crm-integration                   │ │
│  └────────────────────────────────────┘ │
│                ▲                         │
│                │ postMessage              │
│                │ (origin verified)        │
│                ▼                         │
└─────────────────────────────────────────┘
```

### Message Format

**From Queue Management System → CRM:**

```javascript
{
  type: 'open_customer_card',
  payload: { iin: '123456789012' },
  timestamp: 1706389200000
}
```

**From CRM → Queue Management System:**

```javascript
{
  type: 'manager_login',
  payload: { email: 'manager@bank.kz', token: 'abc123' },
  timestamp: 1706389200000
}
```

### Security Checks

**1. Origin Verification (CRITICAL):**

```javascript
handleMessage(event) {
  // Reject messages from unauthorized origins
  if (!this.isAllowedOrigin(event.origin)) {
    console.warn(`Blocked message from: ${event.origin}`)
    return
  }
  // Process message...
}
```

**2. Message Validation:**

```javascript
if (!event.data || typeof event.data !== 'object') {
  console.warn("Invalid message format")
  return
}
```

**3. Payload Sanitization:**

All payloads must be validated before use (check for required fields, data types, etc.).

### API Methods

#### Queue Management System → CRM

| Method | Description | Payload |
|--------|-------------|---------|
| `openCustomerCard(iin)` | Open customer card in CRM | `{ iin: string }` |
| `ticketCalled(number, iin, window)` | Notify ticket called | `{ ticket_number, customer_iin, window_number }` |
| `ticketCompleted(id, serviceId, result)` | Notify ticket completed | `{ ticket_id, actual_service_id, result }` |
| `updateTicketStatus(id, status)` | Update ticket status | `{ ticket_id, status }` |

#### CRM → Queue Management System

| Message Type | Description | Payload |
|--------------|-------------|---------|
| `manager_login` | Manager logs in via CRM SSO | `{ email, token }` |
| `customer_lookup` | Look up customer and create ticket | `{ iin }` |
| `close_ticket` | Force close a ticket | `{ ticketId }` |

### Usage Example

**In manager ticket view (Queue Management System):**

```erb
<div data-controller="crm-integration"
     data-crm-integration-crm-origin-value="<%= ENV['CRM_ALLOWED_ORIGINS'] %>"
     data-crm-integration-enabled-value="true">

  <%= button_tag "Вызвать клиента", data: {
    action: "click->ticket#callNext click->crm-integration#ticketCalled"
  } %>
</div>
```

**In JavaScript (ticket_controller.js):**

```javascript
callNext() {
  // Call next ticket via API
  fetch('/managers/queue/call_next', { method: 'POST' })
    .then(response => response.json())
    .then(data => {
      // Notify CRM via postMessage
      const crmController = this.application.getControllerForElementAndIdentifier(
        document.body,
        'crm-integration'
      )
      crmController.ticketCalled(
        data.ticket_number,
        data.customer_iin,
        data.window_number
      )
    })
}
```

---

## Environment Configuration

### Production `.env`

```bash
# CRM Integration
CRM_ALLOWED_ORIGINS=https://crm.berekebank.kz
WEBSOCKET_ALLOWED_ORIGINS=https://crm.berekebank.kz,https://suo.berekebank.kz
CABLE_HOST=suo.berekebank.kz

# Analytics
GRAFANA_ALLOWED_ORIGINS=https://grafana.berekebank.kz

# CSP Reporting (optional)
CSP_REPORT_URI=https://csp-reporter.berekebank.kz/reports
```

### Development `.env`

```bash
# CRM Integration (local development)
CRM_ALLOWED_ORIGINS=http://localhost:3001
WEBSOCKET_ALLOWED_ORIGINS=http://localhost:3000,http://localhost:3001
CABLE_HOST=localhost:3000

# Grafana (local)
GRAFANA_ALLOWED_ORIGINS=http://localhost:9090
```

### Staging `.env`

```bash
# CRM Integration
CRM_ALLOWED_ORIGINS=https://crm-staging.berekebank.kz
WEBSOCKET_ALLOWED_ORIGINS=https://crm-staging.berekebank.kz,https://suo-staging.berekebank.kz
CABLE_HOST=suo-staging.berekebank.kz

# Analytics
GRAFANA_ALLOWED_ORIGINS=https://grafana-staging.berekebank.kz
```

---

## Security Best Practices

### 1. Always Verify Origins

```javascript
// ❌ BAD: Accepting messages from any origin
window.addEventListener('message', (event) => {
  const { iin } = event.data
  openCustomerCard(iin)  // VULNERABLE!
})

// ✅ GOOD: Verify origin first
window.addEventListener('message', (event) => {
  if (event.origin !== ALLOWED_ORIGIN) {
    return  // Reject unauthorized messages
  }
  const { iin } = event.data
  openCustomerCard(iin)
})
```

### 2. Validate All Payloads

```javascript
// ❌ BAD: Trusting payload data
handleCustomerLookup(payload) {
  window.location.href = `/customers/${payload.iin}`  // XSS vulnerability!
}

// ✅ GOOD: Validate and sanitize
handleCustomerLookup(payload) {
  const { iin } = payload

  if (!iin || !/^\d{12}$/.test(iin)) {
    console.error("Invalid IIN format")
    return
  }

  window.location.href = `/customers/${encodeURIComponent(iin)}`
}
```

### 3. Use HTTPS in Production

```ruby
# config/environments/production.rb
config.force_ssl = true
```

**Effect:**
- All HTTP traffic redirected to HTTPS
- Cookies marked as `Secure` (HTTPS-only)
- HSTS header sent (browsers remember to use HTTPS)

### 4. Restrict CSP Carefully

**Principle:** Start restrictive, loosen only as needed.

```ruby
# ✅ GOOD: Specific sources
policy.script_src :self, 'https://cdn.jsdelivr.net'

# ❌ BAD: Too permissive
policy.script_src :self, :unsafe_inline, :unsafe_eval, :https
```

### 5. Monitor CSP Violations

**Setup monitoring:**

1. Enable CSP reporting: `CSP_REPORT_URI=https://your-csp-reporter.com/reports`
2. Review violations weekly
3. Tighten policy based on findings

### 6. Audit CORS Regularly

**Questions to ask:**
- Do we still need wildcard `*` origins?
- Can we restrict methods/headers further?
- Are preflight cache times appropriate?

---

## Troubleshooting

### Issue 1: Manager interface not loading in CRM iframe

**Symptom:** Blank iframe or error "Refused to display in a frame"

**Diagnosis:**

```bash
# Check browser console for CSP errors
# Look for: "Refused to frame ... because an ancestor violates the following CSP directive: 'frame-ancestors ...'"
```

**Fix:**

1. Verify `CRM_ALLOWED_ORIGINS` includes CRM domain
2. Check CSP `frame-ancestors` directive
3. Ensure no conflicting X-Frame-Options headers

```ruby
# config/application.rb - Remove X-Frame-Options if using CSP
config.action_dispatch.default_headers.delete('X-Frame-Options')
```

### Issue 2: WebSocket connection failing

**Symptom:** No real-time updates, WebSocket errors in console

**Diagnosis:**

```bash
# Check browser console
# Look for: "WebSocket connection to 'ws://...' failed: ..."
```

**Fix:**

1. Verify `CABLE_HOST` environment variable
2. Check CORS `/cable` resource configuration
3. Ensure WebSocket support on load balancer/proxy

```ruby
# config/cable.yml
production:
  adapter: solid_cable
  url: <%= ENV.fetch("CABLE_URL") { "wss://suo.berekebank.kz/cable" } %>
```

### Issue 3: postMessage not received

**Symptom:** Messages sent but not received

**Diagnosis:**

```javascript
// Add logging in crm_integration_controller.js
handleMessage(event) {
  console.log("Received message:", event.origin, event.data)
  // ...
}
```

**Fix:**

1. Verify origin matches exactly (check trailing slashes, ports)
2. Ensure iframe context (check `window.parent !== window`)
3. Check payload structure

### Issue 4: CORS preflight failure

**Symptom:** OPTIONS request returns 403/500

**Diagnosis:**

```bash
# Check server logs for OPTIONS requests
# Look for: "CORS: blocked by CORS policy: No 'Access-Control-Allow-Origin' header"
```

**Fix:**

1. Add missing origin to CORS configuration
2. Verify credentials setting matches request
3. Check methods/headers allowed

### Issue 5: Mixed content blocked

**Symptom:** HTTPS page can't load HTTP resources

**Diagnosis:**

```bash
# Check browser console
# Look for: "Mixed Content: The page at 'https://...' was loaded over HTTPS, but requested an insecure resource 'http://...'"
```

**Fix:**

1. Update all resource URLs to HTTPS
2. Use protocol-relative URLs: `//domain.com/resource`
3. Enable `upgrade_insecure_requests` in CSP

---

## Testing

### Manual Testing

**1. Verify iframe embedding:**

```html
<!-- Create test HTML file -->
<!DOCTYPE html>
<html>
<head><title>CORS Test</title></head>
<body>
  <h1>Testing iframe embedding</h1>
  <iframe src="https://suo.berekebank.kz/managers/dashboard" width="800" height="600"></iframe>
</body>
</html>
```

Serve from different origins and verify CSP allows/blocks correctly.

**2. Verify postMessage:**

```javascript
// In browser console (from CRM context)
const iframe = document.querySelector('iframe')
iframe.contentWindow.postMessage({
  type: 'customer_lookup',
  payload: { iin: '123456789012' }
}, 'https://suo.berekebank.kz')
```

Check Queue Management System console for received message.

### Automated Testing

```ruby
# spec/requests/cors_spec.rb
RSpec.describe "CORS", type: :request do
  it "allows CRM origin for manager endpoints" do
    get "/managers/dashboard", headers: {
      "Origin" => "https://crm.berekebank.kz"
    }

    expect(response.headers["Access-Control-Allow-Origin"]).to eq("https://crm.berekebank.kz")
  end

  it "blocks unauthorized origins" do
    get "/managers/dashboard", headers: {
      "Origin" => "https://evil.com"
    }

    expect(response.headers["Access-Control-Allow-Origin"]).to be_nil
  end
end
```

---

## Summary

**Key Configuration Files:**
- `config/initializers/cors.rb` - CORS middleware
- `config/initializers/content_security_policy.rb` - CSP directives
- `app/javascript/controllers/crm_integration_controller.js` - postMessage API

**Environment Variables:**
- `CRM_ALLOWED_ORIGINS` - Domains that can embed iframe
- `WEBSOCKET_ALLOWED_ORIGINS` - WebSocket connection origins
- `CABLE_HOST` - Action Cable host
- `GRAFANA_ALLOWED_ORIGINS` - Analytics origins
- `CSP_REPORT_URI` - CSP violation reporting endpoint

**Security Checklist:**
- [ ] CORS origins restricted to known domains
- [ ] CSP `frame-ancestors` configured correctly
- [ ] postMessage origins verified on every message
- [ ] HTTPS enforced in production
- [ ] CSP reporting enabled for monitoring
- [ ] Credentials enabled only where needed
- [ ] Sandbox attributes set on iframes
- [ ] Regular security audits scheduled

For questions or issues, contact the security team or refer to Rails Security Guide: https://guides.rubyonrails.org/security.html
