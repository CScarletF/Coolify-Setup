#!/usr/bin/env bash
# scripts/uninstall.sh -- removes the Coolify control plane from this host.
# Requires CONFIRM_UNINSTALL=true. Takes a backup first unless SKIP_BACKUP=true.
# Docker itself, Kubernetes, and containers on the target are not touched.
# Applications Coolify deployed on THIS host are removed with it.
set -euo pipefail
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

load_env
require_root
need_cmd docker

if [[ "${CONFIRM_UNINSTALL:-false}" != true ]]; then
	die "refusing to uninstall. Run: sudo CONFIRM_UNINSTALL=true make uninstall"
fi

if [[ "${SKIP_BACKUP:-false}" != true ]] && container_running coolify-db; then
	info "taking a backup first"
	"$LIB_DIR/backup.sh"
fi

info "removing Coolify-managed and core containers"
ids="$(docker ps -aq --filter label=coolify.managed=true)"
if [[ -n "$ids" ]]; then
	# shellcheck disable=SC2086
	docker rm -f $ids >/dev/null
fi
for c in "${COOLIFY_CORE_CONTAINERS[@]}"; do
	if [[ -n "$(docker ps -a --format '{{.Names}}' --filter "name=^${c}\$")" ]]; then
		docker rm -f "$c" >/dev/null
	fi
done

info "removing Coolify volumes and network"
vols="$(docker volume ls -q | grep -E '^coolify' || true)"
if [[ -n "$vols" ]]; then
	# shellcheck disable=SC2086
	docker volume rm $vols >/dev/null || warn "some volumes could not be removed"
fi
docker network rm coolify >/dev/null 2>&1 || true

info "removing $COOLIFY_DATA_DIR"
rm -rf "$COOLIFY_DATA_DIR"
rm -f "$COOLIFY_RUNNING_FILE"
info "done"
