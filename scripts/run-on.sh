#!/usr/bin/env bash
# scripts/run-on.sh -- runs a host-side script on the control host (locally) or
# on the target (over SSH). Extra VAR=value arguments are passed as environment.
#
# Usage: run-on.sh <control|target> <script-name> [VAR=value ...]
set -euo pipefail
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

[[ $# -ge 2 ]] || die "usage: run-on.sh <control|target> <script-name> [VAR=value ...]"
role="$1"
script="$2"
shift 2

load_env
require_root
[[ -f "$LIB_DIR/$script" ]] || die "script not found: $LIB_DIR/$script"

mapfile -t envs < <(common_env)

case "$role" in
	control)
		info "[control] $script"
		env ROLE=control "${envs[@]}" "$@" bash "$LIB_DIR/$script"
		;;
	target)
		require_vars TARGET_HOST TARGET_USER TARGET_SSH_KEY_PATH
		info "[target] $script on $TARGET_USER@$TARGET_HOST"
		remote_script "$LIB_DIR/$script" ROLE=target "${envs[@]}" "$@"
		;;
	*)
		die "role must be control or target"
		;;
esac
