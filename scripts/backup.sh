#!/usr/bin/env bash
# scripts/backup.sh -- backs up the Coolify control plane on this host.
#
# Writes to BACKUP_PATH:
#   coolify-db-<timestamp>.sql.gz       pg_dump of the Coolify database
#   coolify-config-<timestamp>.tar.gz   source/.env (contains APP_KEY) and ssh/ (server keys)
# Losing APP_KEY makes the database backup unreadable for encrypted fields, so both files matter.
# Container and database names are Coolify defaults; verify them on your version.
set -euo pipefail
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

load_env
require_root
need_cmd docker

src_env="$COOLIFY_DATA_DIR/source/.env"
[[ -f "$src_env" ]] || die "$src_env not found; is Coolify installed here?"
container_running coolify-db || die "coolify-db container is not running"

db_user="$(sed -n 's/^DB_USERNAME=//p' "$src_env")"
db_name="$(sed -n 's/^DB_DATABASE=//p' "$src_env")"
db_user="${db_user:-coolify}"
db_name="${db_name:-coolify}"
ts="$(date +%Y-%m-%d_%H%M%S)"

umask 077
mkdir -p "$BACKUP_PATH"
chmod 700 "$BACKUP_PATH"

info "dumping database $db_name"
docker exec coolify-db pg_dump -U "$db_user" -d "$db_name" | gzip > "$BACKUP_PATH/coolify-db-$ts.sql.gz"

info "archiving configuration and SSH keys"
tar czf "$BACKUP_PATH/coolify-config-$ts.tar.gz" -C / "${COOLIFY_DATA_DIR#/}/source/.env" "${COOLIFY_DATA_DIR#/}/ssh"

info "removing backups older than $BACKUP_RETENTION_DAYS days"
find "$BACKUP_PATH" -maxdepth 1 -name 'coolify-*' -mtime "+$BACKUP_RETENTION_DAYS" -delete

info "backup written to $BACKUP_PATH (timestamp $ts)"
