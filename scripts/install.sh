#!/usr/bin/env bash
# scripts/install.sh -- installs the Coolify control plane on CONTROL_HOST (this machine).
# Idempotent: skips the install when the coolify container already exists.
set -euo pipefail
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

load_env
require_root
require_vars CONTROL_HOST ROOT_USERNAME ROOT_USER_EMAIL ROOT_USER_PASSWORD

ensure_prereqs() {
	local pkgs=() tool
	for tool in curl jq openssl python3; do
		have "$tool" || pkgs+=("$tool")
	done
	if [[ ${#pkgs[@]} -eq 0 ]]; then
		return 0
	fi
	have apt-get || die "missing tools (${pkgs[*]}) and apt-get is not available; install them manually"
	info "installing prerequisites: ${pkgs[*]}"
	apt-get update -qq
	apt-get install -y "${pkgs[@]}"
}

apply_panel_port() {
	local src="$COOLIFY_DATA_DIR/source"
	if [[ "$COOLIFY_PANEL_PORT" == 8000 ]]; then
		return 0
	fi
	[[ -f "$src/.env" && -f "$src/docker-compose.yml" && -f "$src/docker-compose.prod.yml" ]] \
		|| die "Coolify source files not found in $src; cannot apply COOLIFY_PANEL_PORT"
	info "setting panel port to $COOLIFY_PANEL_PORT (APP_PORT; verify against your Coolify version)"
	if grep -q '^APP_PORT=' "$src/.env"; then
		sed -i "s/^APP_PORT=.*/APP_PORT=$COOLIFY_PANEL_PORT/" "$src/.env"
	else
		echo "APP_PORT=$COOLIFY_PANEL_PORT" >> "$src/.env"
	fi
	docker compose --env-file "$src/.env" -f "$src/docker-compose.yml" -f "$src/docker-compose.prod.yml" \
		up -d --remove-orphans --force-recreate
}

info "running control-host preflight"
"$LIB_DIR/run-on.sh" control preflight.sh

ensure_prereqs

if container_running coolify; then
	info "Coolify is already running; skipping install"
else
	tmp="$(mktemp)"
	trap 'rm -f "$tmp"' EXIT
	info "downloading installer from $COOLIFY_INSTALL_URL"
	curl -fsSL "$COOLIFY_INSTALL_URL" -o "$tmp"
	export ROOT_USERNAME ROOT_USER_EMAIL ROOT_USER_PASSWORD
	export AUTOUPDATE="$COOLIFY_AUTOUPDATE"
	if [[ -n "${DOCKER_ADDRESS_POOL_BASE:-}" ]]; then
		export DOCKER_ADDRESS_POOL_BASE
	fi
	if [[ -n "${DOCKER_ADDRESS_POOL_SIZE:-}" ]]; then
		export DOCKER_ADDRESS_POOL_SIZE
	fi
	if [[ -n "${DOCKER_POOL_FORCE_OVERRIDE:-}" ]]; then
		export DOCKER_POOL_FORCE_OVERRIDE
	fi
	info "running installer (version: ${COOLIFY_VERSION:-latest})"
	bash "$tmp" ${COOLIFY_VERSION:+"$COOLIFY_VERSION"}
fi

apply_panel_port

info "waiting for the panel on port $COOLIFY_PANEL_PORT"
if wait_for_http "http://127.0.0.1:$COOLIFY_PANEL_PORT/" 240; then
	info "panel is up: http://$CONTROL_HOST:$COOLIFY_PANEL_PORT"
else
	die "panel did not answer within 240s; check: docker logs coolify"
fi

cat <<EOF

Next steps (manual, one time):
  1. Open http://$CONTROL_HOST:$COOLIFY_PANEL_PORT and log in as $ROOT_USER_EMAIL
  2. Settings -> Advanced: enable API access
  3. Keys & Tokens -> API tokens: create a token with read, write and deploy permissions
     (root if the form makes deploy exclusive; read-only fails with HTTP 403)
  4. Put the token in .env as COOLIFY_API_TOKEN
  5. sudo make prepare-target && sudo make add-server
EOF
