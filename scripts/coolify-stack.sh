#!/usr/bin/env bash
# scripts/coolify-stack.sh -- start, stop or report the Coolify containers on one host.
# ACTION=start|stop|status. Stop records what was running; start restores exactly that.
set -euo pipefail
if [[ -n "${BASH_SOURCE[0]:-}" ]]; then
	# shellcheck source=lib-host.sh
	source "$(dirname "${BASH_SOURCE[0]}")/lib-host.sh"
fi

ACTION="${ACTION:-${1:-status}}"

[[ $EUID -eq 0 ]] || die "must run as root"
have docker || die "docker not found"

case "$ACTION" in
	stop)
		coolify_stop_local
		;;
	start)
		coolify_start_local
		;;
	status)
		docker ps -a --filter label=coolify.managed=true --format 'table {{.Names}}\t{{.Status}}'
		for c in "${COOLIFY_CORE_CONTAINERS[@]}"; do
			if [[ -n "$(docker ps -a --format '{{.Names}}' --filter "name=^${c}\$")" ]]; then
				docker ps -a --format '{{.Names}}\t{{.Status}}' --filter "name=^${c}\$"
			fi
		done
		;;
	*)
		die "ACTION must be start, stop or status"
		;;
esac
