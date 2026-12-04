#!/usr/bin/env bash
# scripts/prepare-target.sh -- prepares TARGET_HOST to be registered in Coolify.
# Runs on the control host and acts on the target over SSH. Idempotent.
# Does not install or reconfigure Docker on the target.
set -euo pipefail
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

load_env
require_root
require_vars CONTROL_HOST TARGET_HOST TARGET_USER TARGET_SSH_KEY_PATH
need_cmd ssh
need_cmd ssh-keygen

info "checking SSH access to $TARGET_USER@$TARGET_HOST"
target_ssh true || die "cannot SSH to the target with $TARGET_SSH_KEY_PATH"
info "checking passwordless sudo"
target_sudo true || die "passwordless sudo is missing for $TARGET_USER on the target"

info "running target preflight"
"$LIB_DIR/run-on.sh" target preflight.sh

mkdir -p "$(dirname "$COOLIFY_SSH_KEY_PATH")"
chmod 700 "$(dirname "$COOLIFY_SSH_KEY_PATH")"
if [[ -f "$COOLIFY_SSH_KEY_PATH" ]]; then
	info "Coolify SSH key already exists: $COOLIFY_SSH_KEY_PATH"
else
	info "generating Coolify SSH key: $COOLIFY_SSH_KEY_PATH"
	ssh-keygen -t ed25519 -N '' -C "coolify@$CONTROL_HOST" -f "$COOLIFY_SSH_KEY_PATH" >/dev/null
fi

pub="$(cat "$COOLIFY_SSH_KEY_PATH.pub")"
home="$(target_sudo getent passwd "$TARGET_COOLIFY_USER" | cut -d: -f6)"
[[ -n "$home" ]] || die "user $TARGET_COOLIFY_USER does not exist on the target"

info "authorizing the Coolify key for $TARGET_COOLIFY_USER ($home/.ssh)"
target_sudo bash -c "mkdir -p '$home/.ssh' && chmod 700 '$home/.ssh' && touch '$home/.ssh/authorized_keys' && chmod 600 '$home/.ssh/authorized_keys' && { grep -qxF '$pub' '$home/.ssh/authorized_keys' || echo '$pub' >> '$home/.ssh/authorized_keys'; } && chown -R '$TARGET_COOLIFY_USER' '$home/.ssh'"

if [[ "$TARGET_COOLIFY_USER" == root ]]; then
	root_login="$(target_sudo sshd -T 2>/dev/null | awk '/^permitrootlogin/ {print $2}')"
	if [[ "$root_login" == no ]]; then
		die "sshd on the target has PermitRootLogin no; set prohibit-password or use a TARGET_COOLIFY_USER with sudo"
	fi
	info "sshd PermitRootLogin: ${root_login:-unknown}"
fi

info "testing Coolify key login and Docker access"
ssh -i "$COOLIFY_SSH_KEY_PATH" -p "$TARGET_SSH_PORT" -o BatchMode=yes -o StrictHostKeyChecking=accept-new \
	"$TARGET_COOLIFY_USER@$TARGET_HOST" 'docker ps >/dev/null && echo docker-ok' \
	|| die "Coolify key login or Docker access failed for $TARGET_COOLIFY_USER"

info "target is ready; next: sudo make add-server"
