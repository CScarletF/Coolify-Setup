#!/usr/bin/env bash
# scripts/add-server.sh -- registers the Coolify SSH key and TARGET_HOST in Coolify through the API.
# Idempotent: existing keys and servers are reused. UUIDs are saved to .state/coolify.json.
#
# The server is created with instant_validate=false. Validating a server makes
# Coolify start its proxy with default ports (80/443), which conflicts with the
# host nginx on the target. Run make proxy-print, apply the ports block in the
# panel, then validate.
#
# Endpoints used (checked against the published API reference): GET/POST /security/keys,
# GET/POST /servers, PATCH /servers/{uuid}. Failures print the API response.
set -euo pipefail
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

load_env
require_root
require_api
require_vars TARGET_HOST COOLIFY_SSH_KEY_PATH
[[ -f "$COOLIFY_SSH_KEY_PATH" ]] || die "Coolify SSH key missing: run make prepare-target first"

info "checking API access at $COOLIFY_API_URL"
api GET /servers >/dev/null || die "API check failed; is API access enabled and the token valid?"

key_uuid="$(find_uuid /security/keys "$COOLIFY_KEY_NAME")"
if [[ -n "$key_uuid" ]]; then
	info "private key already registered: $key_uuid"
else
	body="$(jq -n --arg name "$COOLIFY_KEY_NAME" --arg desc "Managed by coolify-setup" \
		--rawfile key "$COOLIFY_SSH_KEY_PATH" '{name:$name, description:$desc, private_key:$key}')"
	key_uuid="$(api POST /security/keys "$body" | jq -r '.uuid')"
	info "private key registered: $key_uuid"
fi
state_set private_key_uuid "$key_uuid"

create_proxy_type="${ADD_SERVER_PROXY_TYPE:-}"
if [[ -z "$create_proxy_type" && "$TARGET_PROXY_TYPE" == none ]]; then
	create_proxy_type=none
fi

server_uuid="$(find_uuid /servers "$COOLIFY_SERVER_NAME")"
if [[ -n "$server_uuid" ]]; then
	info "server already registered: $server_uuid"
else
	body="$(jq -n --arg name "$COOLIFY_SERVER_NAME" --arg ip "$TARGET_HOST" --argjson port "$TARGET_SSH_PORT" \
		--arg user "$TARGET_COOLIFY_USER" --arg key "$key_uuid" --arg ptype "$create_proxy_type" '
		{name:$name, description:"Managed by coolify-setup", ip:$ip, port:$port, user:$user,
		 private_key_uuid:$key, is_build_server:false, instant_validate:false}
		+ (if $ptype != "" then {proxy_type:$ptype} else {} end)')"
	server_uuid="$(api POST /servers "$body" | jq -r '.uuid')"
	info "server registered: $server_uuid"
fi
state_set server_uuid "$server_uuid"

if [[ "$TARGET_PROXY_TYPE" == none ]]; then
	if api PATCH "/servers/$server_uuid" '{"proxy_type":"none"}' >/dev/null; then
		info "proxy type set to none on the server"
	else
		warn "could not set proxy type none (changing proxy_type needs a token with write and deploy permissions); set it in the panel: Servers -> $COOLIFY_SERVER_NAME -> Proxy"
	fi
fi

if [[ -n "${TARGET_CONCURRENT_BUILDS:-}" ]]; then
	if API_QUIET=1 api PATCH "/servers/$server_uuid" "$(jq -n --argjson n "$TARGET_CONCURRENT_BUILDS" '{concurrent_builds:$n}')" >/dev/null; then
		info "concurrent builds set to $TARGET_CONCURRENT_BUILDS"
	else
		warn "could not set concurrent builds; set it in the panel (server settings)"
	fi
fi

if [[ "$TARGET_PROXY_TYPE" == none ]]; then
	cat <<EOF

Next steps (TARGET_PROXY_TYPE=none: no Coolify proxy on the target):
  1. In the panel: Servers -> $COOLIFY_SERVER_NAME -> validate the server
  2. sudo make bootstrap
EOF
else
	cat <<EOF

Next steps (TARGET_PROXY_TYPE=$TARGET_PROXY_TYPE):
  1. sudo make proxy-print        (ports block for the target proxy)
  2. In the panel: Servers -> $COOLIFY_SERVER_NAME -> Proxy -> Configuration, apply the block
  3. Start the proxy. Coolify refuses while port 80 or 443 is in use on the target
     (upstream issues #2878, #3693, #6234); use TARGET_PROXY_TYPE=none on such hosts
  4. sudo make proxy-verify
  5. sudo make bootstrap
EOF
fi
