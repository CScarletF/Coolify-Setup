#!/usr/bin/env bash
# scripts/seed-admin.sh -- runs the app's admin seed inside the Coolify-deployed app container.
# The seed only creates an admin when none exists, so it is safe to repeat.
# The container is found by name: Coolify names compose containers
# <service>-<application uuid>-<timestamp>. Set APP_SEED_CONTAINER to override.
set -euo pipefail
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

load_env
require_root
require_vars TARGET_HOST TARGET_USER TARGET_SSH_KEY_PATH

container="${APP_SEED_CONTAINER:-}"
if [[ -z "$container" ]]; then
	app_uuid="$(state_get app_uuid)"
	[[ -n "$app_uuid" ]] || die "no application recorded; run make bootstrap first"
	container="$(target_sudo docker ps --format '{{.Names}}' | grep -E "^app-${app_uuid}" | head -n1 || true)"
fi
[[ -n "$container" ]] || die "app container not found on the target; is the application deployed and running?"

info "running seed in $container: $APP_SEED_COMMAND"
target_sudo docker exec "$container" sh -c "$APP_SEED_COMMAND"
