#!/usr/bin/env bash
# scripts/app-switch.sh -- controls the two deployment modes of app-framework on the target.
#
# Usage: app-switch.sh <compose|coolify> <on|off|status|deploy>
#
# compose  docker compose on the target, using TARGET_APP_COMPOSE_FILE (host nginx stays untouched)
# coolify  the Coolify application, through the API (never docker stop: Coolify would restart it)
# Both modes can run at the same time. Compose env changes need a full recreate,
# which the app repo's setup.py does; this script only starts and stops.
set -euo pipefail
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

load_env
require_root
require_vars TARGET_HOST TARGET_USER TARGET_SSH_KEY_PATH

mode="${1:-}"
action="${2:-}"
[[ -n "$mode" && -n "$action" ]] || die "usage: app-switch.sh <compose|coolify> <on|off|status|deploy>"

compose_cmd() {
	target_sudo docker compose -f "$TARGET_APP_COMPOSE_FILE" "$@"
}

# Current Coolify documents POST for start, stop and deploy; older releases used GET.
api_action() {
	if ! API_QUIET=1 api POST "$1" | jq -r '.message // .'; then
		api GET "$1" | jq -r '.message // .'
	fi
}

coolify_uuid() {
	local uuid
	uuid="$(state_get app_uuid)"
	[[ -n "$uuid" ]] || die "no Coolify application recorded; run make bootstrap first"
	echo "$uuid"
}

case "$mode" in
	compose)
		case "$action" in
			on) compose_cmd up -d ;;
			off) compose_cmd down ;;
			status) compose_cmd ps ;;
			*) die "compose supports on, off, status" ;;
		esac
		;;
	coolify)
		require_api
		uuid="$(coolify_uuid)"
		case "$action" in
			on)
				api_action "/applications/$uuid/start"
				;;
			off)
				api_action "/applications/$uuid/stop"
				;;
			deploy)
				api_action "/deploy?uuid=$uuid&force=false"
				;;
			status)
				echo "status: $(api GET "/applications/$uuid" | jq -r '.status')"
				;;
			*)
				die "coolify supports on, off, status, deploy"
				;;
		esac
		;;
	*)
		die "mode must be compose or coolify"
		;;
esac
