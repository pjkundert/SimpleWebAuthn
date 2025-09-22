# SimpleWebAuthn Makefile
.PHONY: help install test build example example-tunnel example-local clean

# Default target
help:
	@echo "SimpleWebAuthn Development Commands"
	@echo ""
	@echo "Setup:"
	@echo "  install          Install dependencies for all packages"
	@echo ""
	@echo "Development:"
	@echo "  test             Run tests for all packages"
	@echo "  test-browser     Run browser package tests"
	@echo "  test-server      Run server package tests"
	@echo "  build            Build all packages"
	@echo "  build-browser    Build browser package"
	@echo "  build-server     Build server package"
	@echo ""
	@echo "Example Project:"
	@echo "  example          Start example server locally (http://localhost:8000)"
	@echo "  example-tunnel   Start example with Cloudflare tunnel (requires SUBDOMAIN env var)"
	@echo ""
	@echo "Cloudflare Tunnel Setup:"
	@echo "  tunnel-setup     Complete tunnel setup (login, create, config, DNS)"
	@echo "  tunnel-config    Generate ~/.cloudflared/config.yml from existing tunnel"
	@echo "  tunnel-info      Show tunnel information and CNAME target"
	@echo ""
	@echo "Utilities:"
	@echo "  clean            Clean build artifacts and dependencies"
	@echo ""
	@echo "Environment Variables for example-tunnel:"
	@echo "  SUBDOMAIN        Required: subdomain for Cloudflare tunnel (e.g., 'webauthn-demo')"
	@echo "  DOMAIN           Optional: your domain name (default: 'your-domain.com')"
	@echo "  TUNNEL_NAME      Optional: tunnel name (default: simplewebauthn-example)"
	@echo ""
	@echo "For local development with custom configuration:"
	@echo "  RP_ID=custom.domain make example                    # Use custom RP_ID"
	@echo "  RP_ID=test.com EXPECTED_ORIGIN=https://test.com make example  # Custom origin"

# Install dependencies
install:
	deno install

# Test targets
test: test-browser test-server

test-browser:
	deno task test:browser

test-server:
	deno task test:server

# Build targets
build: build-browser build-server

build-browser:
	deno task build:browser

build-server:
	deno task build:server

# Example project targets
.PHONY: example
example:
	@echo "Starting SimpleWebAuthn example server locally..."
	@echo "Server will be available at: http://localhost:8000"
	@echo "Using RP_ID: localhost (default for local development)"
	@cd example && npm install && RP_ID=localhost npm start

example-tunnel:
	@if [ -z "$(SUBDOMAIN)" ]; then \
		echo "Error: SUBDOMAIN environment variable is required"; \
		echo "Usage: make example-tunnel SUBDOMAIN=your-subdomain [DOMAIN=your-domain.com]"; \
		echo "Example: make example-tunnel SUBDOMAIN=webauthn-demo DOMAIN=example.com"; \
		echo ""; \
		echo "See CLAUDE.md for tunnel setup instructions"; \
		exit 1; \
	fi
	@TUNNEL_DOMAIN=$(or $(DOMAIN),your-domain.com); \
	TUNNEL_RP_ID=$(SUBDOMAIN).$$TUNNEL_DOMAIN; \
	echo "Setting up Cloudflare tunnel for subdomain: $(SUBDOMAIN)"; \
	echo "Tunnel will be available at: https://$$TUNNEL_RP_ID"; \
	echo "Using RP_ID: $$TUNNEL_RP_ID"; \
	echo ""; \
	echo "Starting example server and tunnel..."; \
	cd example && npm install && \
	( \
		echo "Starting local server (HTTP mode for tunnel)..."; \
		RP_ID=$$TUNNEL_RP_ID EXPECTED_ORIGIN=https://$$TUNNEL_RP_ID npm start & \
		SERVER_PID=$$!; \
		sleep 3; \
		echo "Starting Cloudflare tunnel..."; \
		if [ -f ~/.cloudflared/config.yml ]; then \
			echo "Using configured tunnel..."; \
			cloudflared tunnel run $(or $(TUNNEL_NAME),simplewebauthn-example) || \
			(kill $$SERVER_PID 2>/dev/null; exit 1); \
		else \
			echo "No tunnel config found, using quick tunnel..."; \
			echo "Note: Quick tunnel will provide a random URL, not your specified subdomain"; \
			cloudflared tunnel --url http://localhost:8000 || \
			(kill $$SERVER_PID 2>/dev/null; exit 1); \
		fi \
	)

# Cloudflare tunnel setup targets
tunnel-setup:
	@if [ -z "$(DOMAIN)" ]; then \
		echo "Error: DOMAIN environment variable is required"; \
		echo "Usage: make tunnel-setup DOMAIN=your-domain.com [TUNNEL_NAME=tunnel-name]"; \
		echo "Example: make tunnel-setup DOMAIN=dominionrnd.com TUNNEL_NAME=simplewebauthn-example"; \
		exit 1; \
	fi
	@TUNNEL_NAME_VAR=$(or $(TUNNEL_NAME),simplewebauthn-example); \
	echo "🚀 Setting up Cloudflare tunnel: $$TUNNEL_NAME_VAR"; \
	echo "📝 Step 1: Login to Cloudflare..."; \
	cloudflared tunnel login; \
	echo ""; \
	echo "📝 Step 2: Creating tunnel..."; \
	cloudflared tunnel create $$TUNNEL_NAME_VAR; \
	echo ""; \
	echo "📝 Step 3: Generating config file..."; \
	make tunnel-config DOMAIN=$(DOMAIN) TUNNEL_NAME=$$TUNNEL_NAME_VAR; \
	echo ""; \
	echo "📝 Step 4: Setting up DNS route..."; \
	cloudflared tunnel route dns $$TUNNEL_NAME_VAR "*.$(DOMAIN)"; \
	echo ""; \
	echo "✅ Tunnel setup complete!"; \
	echo ""; \
	echo "⚠️  IMPORTANT: You must manually create a CNAME record in Cloudflare:"; \
	TUNNEL_UUID=$$(cloudflared tunnel list --output json | jq -r --arg name "$$TUNNEL_NAME_VAR" '.[] | select(.name == $$name) | .id' 2>/dev/null || echo "TUNNEL_UUID"); \
	echo "   Record Type: CNAME"; \
	echo "   Name: *.$(DOMAIN)"; \
	echo "   Target: $$TUNNEL_UUID.cfargotunnel.com"; \
	echo ""; \
	echo "🔧 You can now use: make example-tunnel SUBDOMAIN=your-subdomain DOMAIN=$(DOMAIN)"

tunnel-config:
	@if [ -z "$(DOMAIN)" ]; then \
		echo "Error: DOMAIN required"; \
		exit 1; \
	fi
	@TUNNEL_NAME_VAR=$(or $(TUNNEL_NAME),simplewebauthn-example); \
	CONFIG_DIR=~/.cloudflared; \
	mkdir -p $$CONFIG_DIR; \
	TUNNEL_UUID=$$(cloudflared tunnel list --output json | jq -r --arg name "$$TUNNEL_NAME_VAR" '.[] | select(.name == $$name) | .id' 2>/dev/null); \
	if [ -z "$$TUNNEL_UUID" ]; then \
		echo "Error: Could not find tunnel UUID for $$TUNNEL_NAME_VAR"; \
		echo "Make sure the tunnel exists: cloudflared tunnel list"; \
		exit 1; \
	fi; \
	echo "tunnel: $$TUNNEL_NAME_VAR" > $$CONFIG_DIR/config.yml; \
	echo "credentials-file: $$CONFIG_DIR/$$TUNNEL_UUID.json" >> $$CONFIG_DIR/config.yml; \
	echo "" >> $$CONFIG_DIR/config.yml; \
	echo "ingress:" >> $$CONFIG_DIR/config.yml; \
	echo "  - hostname: \"*.$(DOMAIN)\"" >> $$CONFIG_DIR/config.yml; \
	echo "    service: http://localhost:8000" >> $$CONFIG_DIR/config.yml; \
	echo "  - service: http_status:404" >> $$CONFIG_DIR/config.yml; \
	echo "✅ Generated config file: $$CONFIG_DIR/config.yml"; \
	echo "📄 Config contents:"; \
	cat $$CONFIG_DIR/config.yml

tunnel-info:
	@TUNNEL_NAME_VAR=$(or $(TUNNEL_NAME),simplewebauthn-example); \
	echo "📊 Tunnel Information for: $$TUNNEL_NAME_VAR"; \
	echo ""; \
	if cloudflared tunnel list --name $$TUNNEL_NAME_VAR >/dev/null 2>&1; then \
		cloudflared tunnel info $$TUNNEL_NAME_VAR; \
		echo ""; \
		TUNNEL_UUID=$$(cloudflared tunnel list --output json | jq -r --arg name "$$TUNNEL_NAME_VAR" '.[] | select(.name == $$name) | .id' 2>/dev/null); \
		echo "🔗 CNAME Target: $$TUNNEL_UUID.cfargotunnel.com"; \
	else \
		echo "❌ Tunnel '$$TUNNEL_NAME_VAR' not found"; \
		echo "📋 Available tunnels:"; \
		cloudflared tunnel list; \
	fi

# Utility targets
clean:
	@echo "Cleaning build artifacts..."
	rm -rf packages/*/npm
	rm -rf packages/*/docs
	rm -rf example/node_modules
	rm -rf cov_profile
	rm -rf html_cov
	rm -f cov.lcov
	@echo "Clean complete"
