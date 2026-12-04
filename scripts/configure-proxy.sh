#!/usr/bin/env bash
# scripts/configure-proxy.sh -- print or verify the Traefik port mapping on the target.
#
# Usage: configure-proxy.sh print|verify
#
# print   shows the ports block to paste into the server's proxy configuration
#         (panel: Servers -> target -> Proxy -> Configuration). Applying it is a
#         manual step: this repo does not assume Coolify's API can edit it.
# verify  checks that the running coolify-proxy container on the target publishes
#         exactly the ports configured in .env.
set -euo pipefail
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

load_env
require_root
require_vars TARGET_HOST TARGET_USER TARGET_SSH_KEY_PATH

action="${1:-verify}"

print_ports() {
	echo "ports:"
	echo "  - '$TARGET_PROXY_HTTP_PORT:80'"
	echo "  - '$TARGET_PROXY_HTTPS_PORT:443'"
	echo "  - '$TARGET_PROXY_HTTPS_PORT:443/udp'"
	if [[ -n "${TARGET_PROXY_DASHBOARD_PORT:-}" ]]; then
		echo "  - '$TARGET_PROXY_DASHBOARD_PORT:8080'"
	fi
}

check_map() {
	local container_port="$1" host_port="$2" ports="$3"
	if grep -qE "^${container_port}/tcp -> .*:${host_port}\$" <<< "$ports"; then
		echo "PASS: ${container_port}/tcp -> host $host_port"
	else
		echo "FAIL: expected ${container_port}/tcp -> host $host_port" >&2
		return 1
	fi
}

case "$action" in
	print)
		if [[ "$TARGET_PROXY_TYPE" != traefik ]]; then
			info "TARGET_PROXY_TYPE=$TARGET_PROXY_TYPE: Coolify runs no proxy on the target; nothing to apply"
			exit 0
		fi
		echo "Note: Coolify refuses to start the proxy while port 80 or 443 answers on the target,"
		echo "even with remapped ports (upstream issues #2878, #3693, #6234)."
		echo
		echo "Replace the proxy service's ports section with:"
		echo
		print_ports
		echo
		echo "Then: Proxy -> Save -> Restart proxy, and run: sudo make proxy-verify"
		echo "Domains must use the http:// scheme (no TLS without public 80/443)."
		;;
	verify)
		if [[ "$TARGET_PROXY_TYPE" != traefik ]]; then
			info "TARGET_PROXY_TYPE=$TARGET_PROXY_TYPE; nothing to verify"
			exit 0
		fi
		ports="$(target_sudo docker port coolify-proxy 2>/dev/null)" \
			|| die "coolify-proxy is not running on the target (start it in the panel, then retry)"
		rc=0
		check_map 80 "$TARGET_PROXY_HTTP_PORT" "$ports" || rc=1
		check_map 443 "$TARGET_PROXY_HTTPS_PORT" "$ports" || rc=1
		if [[ -n "${TARGET_PROXY_DASHBOARD_PORT:-}" ]]; then
			check_map 8080 "$TARGET_PROXY_DASHBOARD_PORT" "$ports" || rc=1
		elif grep -q '^8080/tcp' <<< "$ports"; then
			echo "FAIL: dashboard mapping 8080/tcp is published but TARGET_PROXY_DASHBOARD_PORT is empty" >&2
			rc=1
		else
			echo "PASS: no dashboard mapping"
		fi
		exit "$rc"
		;;
	*)
		die "usage: configure-proxy.sh print|verify"
		;;
esac
