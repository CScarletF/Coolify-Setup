#!/usr/bin/env bash
# scripts/test-install.sh -- repeatable installation test.
#
# 1. preflight on both hosts
# 2. proxy ports on the target match .env (TARGET_PROXY_TYPE=traefik only)
# 3. a throwaway container (TEST_IMAGE) is deployed to the target through Coolify
# 4. a request must reach it: on TEST_HOST_PORT (proxy type none) or through the proxy with the test hostname
# 5. the throwaway application is deleted
# 6. app-framework's committed table_core.py files are not older than their table.json
#
# Needs the target to pull TEST_IMAGE (Docker Hub access, or set TEST_IMAGE to a reachable image).
# Endpoints used (checked against the published API reference): POST /applications/dockerimage,
# GET /applications/{uuid}, DELETE /applications/{uuid}.
set -euo pipefail
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

load_env
require_root
require_api
require_vars TARGET_HOST TARGET_USER TARGET_SSH_KEY_PATH

PASSED=0
FAILED=0
test_uuid=""

ok() {
	echo "PASS: $*"
	PASSED=$((PASSED + 1))
}

ko() {
	echo "FAIL: $*" >&2
	FAILED=$((FAILED + 1))
}

cleanup() {
	if [[ -n "$test_uuid" ]]; then
		api DELETE "/applications/$test_uuid?delete_volumes=true&docker_cleanup=true" >/dev/null || \
			warn "could not delete test application $test_uuid; remove it in the panel"
	fi
}
trap cleanup EXIT

step_preflight() {
	if "$LIB_DIR/run-on.sh" control preflight.sh >/dev/null && "$LIB_DIR/run-on.sh" target preflight.sh >/dev/null; then
		ok "preflight on control and target"
	else
		ko "preflight failed; run make preflight for details"
	fi
}

step_proxy() {
	if [[ "$TARGET_PROXY_TYPE" != traefik ]]; then
		ok "proxy type is $TARGET_PROXY_TYPE; proxy port check skipped"
		return 0
	fi
	if "$LIB_DIR/configure-proxy.sh" verify >/dev/null; then
		ok "target proxy ports match .env"
	else
		ko "target proxy ports differ from .env; run make proxy-verify"
	fi
}

step_deploy() {
	local server project name tag host status waited=0 code body
	server="$(state_get server_uuid)"
	project="$(state_get project_uuid)"
	if [[ -z "$server" || -z "$project" ]]; then
		ko "server or project not recorded; run make add-server and make bootstrap first"
		return 0
	fi
	name="${TEST_IMAGE%%:*}"
	tag="${TEST_IMAGE#*:}"
	[[ "$tag" == "$TEST_IMAGE" ]] && tag=latest
	host="coolify-test-$$.$APPS_DOMAIN"
	body="$(jq -n --arg p "$project" --arg s "$server" --arg e "$COOLIFY_ENVIRONMENT" --arg n "$name" --arg t "$tag" \
		--arg port "$TEST_IMAGE_PORT" --arg nm "coolify-setup-test-$$" \
		'{project_uuid:$p, server_uuid:$s, environment_name:$e, docker_registry_image_name:$n,
		  docker_registry_image_tag:$t, ports_exposes:$port, name:$nm, instant_deploy:true, is_force_https_enabled:false}')"
	if [[ "$TARGET_PROXY_TYPE" == none ]]; then
		body="$(jq --arg pm "$TEST_HOST_PORT:$TEST_IMAGE_PORT" '. + {ports_mappings:$pm, autogenerate_domain:false}' <<< "$body")"
		test_url="http://$TARGET_HOST:$TEST_HOST_PORT/"
	else
		body="$(jq --arg d "$APPS_SCHEME://$host" '. + {domains:$d}' <<< "$body")"
		test_url="http://$TARGET_HOST:$TARGET_PROXY_HTTP_PORT/"
	fi
	test_uuid="$(api POST /applications/dockerimage "$body" | jq -r '.uuid')" || { ko "could not create test application"; return 0; }
	info "test application $test_uuid deploying ($TEST_IMAGE) with host $host"
	while true; do
		status="$(api GET "/applications/$test_uuid" | jq -r '.status // empty')"
		info "test application status: ${status:-unknown} (${waited}s of ${TEST_DEPLOY_TIMEOUT}s)"
		if [[ "$status" == running* ]]; then
			ok "test application running ($status)"
			break
		fi
		if [[ $waited -ge $TEST_DEPLOY_TIMEOUT ]]; then
			ko "test application not running after ${TEST_DEPLOY_TIMEOUT}s (status: ${status:-unknown}); read the deployment log in the panel"
			return 0
		fi
		sleep 5
		waited=$((waited + 5))
	done
	sleep 5
	code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 -H "Host: $host" "$test_url" || true)"
	if [[ "$code" == 200 ]]; then
		ok "request to the test container returned HTTP 200"
	else
		ko "request to the test container returned HTTP ${code:-none}"
	fi
}

step_table_core() {
	local out rc=0
	out="$(target_ssh "$TARGET_SUDO env CHECKOUT=$(printf '%q' "$TARGET_APP_CHECKOUT") bash -s" <<'REMOTE'
set -eu
cd "$CHECKOUT"
owner="$(stat -c %U .)"
for d in modules/*/; do
	m="${d%/}"
	if [ -f "$m/table.json" ] && [ -f "$m/table_core.py" ]; then
		if ! sudo -H -u "$owner" git ls-files --error-unmatch "$m/table_core.py" >/dev/null 2>&1; then
			echo "UNTRACKED:$m"
			continue
		fi
		a="$(sudo -H -u "$owner" git log -1 --format=%ct -- "$m/table.json")"
		b="$(sudo -H -u "$owner" git log -1 --format=%ct -- "$m/table_core.py")"
		if [ -z "$a" ] || [ -z "$b" ]; then
			echo "UNTRACKED:$m"
		elif [ "$a" -gt "$b" ]; then
			echo "STALE:$m"
		fi
	fi
done
REMOTE
)" || rc=$?
	if [[ $rc -ne 0 ]]; then
		ko "could not read the checkout at $TARGET_APP_CHECKOUT on the target"
	elif [[ -z "$out" ]]; then
		ok "table_core.py is committed and not older than table.json in any module"
	else
		ko "table_core.py problems (regenerate and commit): $(echo "$out" | tr '\n' ' ')"
	fi
}

step_preflight
step_proxy
step_deploy
step_table_core

echo "== result: $PASSED passed, $FAILED failed =="
[[ $FAILED -eq 0 ]]
