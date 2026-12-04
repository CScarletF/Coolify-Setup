#!/usr/bin/env bash
# scripts/lib.sh -- helpers for scripts that run on the control host. Sourced,
# never run directly. Host-side helpers live in lib-host.sh; this file adds env
# loading, SSH to the target, local state and the Coolify API.

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$LIB_DIR")"
ENV_FILE="${ENV_FILE:-$REPO_ROOT/.env}"
STATE_DIR_LOCAL="$REPO_ROOT/.state"
STATE_JSON="$STATE_DIR_LOCAL/coolify.json"
SECRETS_DIR="$REPO_ROOT/.secrets"

# shellcheck source=lib-host.sh
source "$LIB_DIR/lib-host.sh"

# Variables forwarded to host-side scripts (see run-on.sh).
COMMON_VARS=(
	COOLIFY_PANEL_PORT COOLIFY_DATA_DIR
	TARGET_PROXY_TYPE TARGET_PROXY_HTTP_PORT TARGET_PROXY_HTTPS_PORT TARGET_PROXY_DASHBOARD_PORT
	APP_HOST_PORT TEST_HOST_PORT
	DOCKER_ADDRESS_POOL_BASE DOCKER_ADDRESS_POOL_SIZE
	K8S_POD_CIDR K8S_SERVICE_CIDR K8S_READY_TIMEOUT K8S_ON_STOPS_COOLIFY
	PREFLIGHT_MIN_RAM_MB PREFLIGHT_MIN_DISK_GB CONFIRM_TEARDOWN
)

apply_defaults() {
	: "${TARGET_SSH_PORT:=22}"
	: "${TARGET_SUDO:=sudo}"
	: "${TARGET_COOLIFY_USER:=root}"
	: "${COOLIFY_SSH_KEY_PATH:=$SECRETS_DIR/coolify_target_key}"
	: "${COOLIFY_KEY_NAME:=coolify-target-key}"
	: "${COOLIFY_SERVER_NAME:=jenkins-target}"
	: "${COOLIFY_PROJECT_NAME:=app-framework}"
	: "${COOLIFY_ENVIRONMENT:=production}"
	: "${COOLIFY_INSTALL_URL:=https://cdn.coollabs.io/coolify/install.sh}"
	: "${COOLIFY_AUTOUPDATE:=false}"
	: "${COOLIFY_PANEL_PORT:=8000}"
	: "${COOLIFY_DATA_DIR:=/data/coolify}"
	: "${K8S_POD_CIDR:=10.244.0.0/16}"
	: "${K8S_SERVICE_CIDR:=10.96.0.0/12}"
	: "${K8S_READY_TIMEOUT:=300}"
	: "${K8S_ON_STOPS_COOLIFY:=true}"
	: "${CONFIRM_TEARDOWN:=false}"
	: "${PREFLIGHT_MIN_RAM_MB:=2048}"
	: "${PREFLIGHT_MIN_DISK_GB:=30}"
	: "${TARGET_CONCURRENT_BUILDS:=1}"
	: "${TARGET_PROXY_TYPE:=none}"
	: "${APP_HOST_PORT:=8082}"
	: "${TEST_HOST_PORT:=8083}"
	: "${TARGET_PROXY_HTTP_PORT:=8081}"
	: "${TARGET_PROXY_HTTPS_PORT:=8444}"
	: "${APPS_DOMAIN:=coolify.lab}"
	: "${APPS_SCHEME:=http}"
	: "${APP_NAME:=app-framework}"
	: "${APP_SUBDOMAIN:=$APP_NAME}"
	: "${APP_GIT_BRANCH:=main}"
	: "${APP_BASE_DIRECTORY:=/core/docker}"
	: "${APP_COMPOSE_FILE:=/docker-compose.coolify.yml}"
	: "${APP_WEB_PORT:=8080}"
	: "${APP_DB_NAME:=app_framework_coolify}"
	: "${APP_ENV_FILE:=$REPO_ROOT/config/app.env}"
	: "${APP_SEED_COMMAND:=python core/backend/seed_admin.py}"
	: "${ALLOW_DEFAULT_ADMIN:=false}"
	: "${TARGET_APP_CHECKOUT:=/home/jenkins/app-framework}"
	: "${TARGET_APP_COMPOSE_FILE:=$TARGET_APP_CHECKOUT/core/docker/docker-compose.yml}"
	: "${TEST_IMAGE:=nginx:alpine}"
	: "${TEST_IMAGE_PORT:=80}"
	: "${TEST_DEPLOY_TIMEOUT:=240}"
	: "${BACKUP_PATH:=/var/backups/coolify}"
	: "${BACKUP_RETENTION_DAYS:=14}"
	: "${COOLIFY_API_URL:=http://${CONTROL_HOST:-127.0.0.1}:${COOLIFY_PANEL_PORT}/api/v1}"
	if [[ "$TARGET_SUDO" == none ]]; then
		TARGET_SUDO=""
	fi
	if [[ "$APP_ENV_FILE" != /* ]]; then
		APP_ENV_FILE="$REPO_ROOT/$APP_ENV_FILE"
	fi
	if [[ "$COOLIFY_SSH_KEY_PATH" != /* ]]; then
		COOLIFY_SSH_KEY_PATH="$REPO_ROOT/$COOLIFY_SSH_KEY_PATH"
	fi
}

load_env() {
	[[ -f "$ENV_FILE" ]] || die "$ENV_FILE not found. Copy .env.example to .env and fill it in."
	set -a
	# shellcheck source=/dev/null
	source "$ENV_FILE"
	set +a
	apply_defaults
}

require_vars() {
	local var
	for var in "$@"; do
		if [[ -z "${!var:-}" ]]; then
			die "$var is not set in $ENV_FILE."
		fi
	done
}

require_root() {
	if [[ $EUID -ne 0 ]]; then
		die "Must run as root (sudo)."
	fi
}

need_cmd() {
	have "$1" || die "Required command not found: $1"
}

# Emits one VAR=value line per forwarded variable.
common_env() {
	local var
	for var in "${COMMON_VARS[@]}"; do
		printf '%s=%s\n' "$var" "${!var:-}"
	done
}

# --- target access ----------------------------------------------------------

target_ssh() {
	ssh -i "$TARGET_SSH_KEY_PATH" -p "$TARGET_SSH_PORT" \
		-o BatchMode=yes -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10 \
		"$TARGET_USER@$TARGET_HOST" "$@"
}

# target_sudo <command> [args...] -- runs a command as root on the target.
target_sudo() {
	local cmd
	cmd="$(printf '%q ' "$@")"
	target_ssh "$TARGET_SUDO bash -c $(printf '%q' "$cmd")"
}

# remote_script <script> [VAR=value ...] -- runs a host-side script as root on the target.
remote_script() {
	local script="$1"
	shift
	local envs="" kv
	for kv in "$@"; do
		envs+="$(printf '%q ' "$kv")"
	done
	cat "$LIB_DIR/lib-host.sh" "$script" | target_ssh "$TARGET_SUDO env $envs bash -s"
}

# --- local state ------------------------------------------------------------

state_get() {
	if [[ -f "$STATE_JSON" ]]; then
		jq -r --arg k "$1" '.[$k] // empty' "$STATE_JSON"
	fi
}

state_set() {
	local tmp
	mkdir -p "$STATE_DIR_LOCAL"
	[[ -f "$STATE_JSON" ]] || echo '{}' > "$STATE_JSON"
	tmp="$(mktemp)"
	jq --arg k "$1" --arg v "$2" '.[$k] = $v' "$STATE_JSON" > "$tmp"
	mv "$tmp" "$STATE_JSON"
	chmod 600 "$STATE_JSON"
}

# --- Coolify API ------------------------------------------------------------

# api METHOD PATH [JSON_BODY] -- prints the response body; returns 1 on HTTP >= 400.
# Set API_QUIET=1 to suppress the error report.
api() {
	local method="$1" path="$2" body="${3:-}" out code
	local args
	out="$(mktemp)"
	args=(-sS -o "$out" -w '%{http_code}' -X "$method"
		-H "Authorization: Bearer $COOLIFY_API_TOKEN"
		-H 'Accept: application/json')
	if [[ -n "$body" ]]; then
		args+=(-H 'Content-Type: application/json' -d "$body")
	fi
	if ! code="$(curl "${args[@]}" "$COOLIFY_API_URL$path")"; then
		rm -f "$out"
		echo "API request failed: $method $COOLIFY_API_URL$path" >&2
		return 1
	fi
	if [[ "$code" -ge 400 ]]; then
		if [[ -z "${API_QUIET:-}" ]]; then
			echo "API $method $path -> HTTP $code" >&2
			cat "$out" >&2
			echo >&2
		fi
		rm -f "$out"
		return 1
	fi
	cat "$out"
	rm -f "$out"
}

# find_uuid <list-path> <name> -- prints the uuid of the item with that name, or nothing.
find_uuid() {
	api GET "$1" | jq -r --arg n "$2" 'first(.[] | select(.name == $n) | .uuid) // empty'
}

require_api() {
	require_vars CONTROL_HOST COOLIFY_API_TOKEN
	need_cmd curl
	need_cmd jq
}

wait_for_http() {
	local url="$1" timeout="${2:-180}" waited=0 code
	while true; do
		code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$url" || true)"
		case "$code" in
			200|301|302|401|403)
				return 0
				;;
		esac
		if [[ $waited -ge $timeout ]]; then
			return 1
		fi
		sleep 5
		waited=$((waited + 5))
	done
}
