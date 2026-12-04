#!/usr/bin/env bash
# scripts/bootstrap.sh -- creates the Coolify project and application, and pushes
# the app's environment variables, all from .env and config/app.env.
# Idempotent: existing projects and applications are reused, variables are upserted.
#
# Endpoints used (checked against the published API reference): GET/POST /projects,
# GET /applications, POST /applications/public or /applications/private-deploy-key,
# GET/POST /security/keys, POST/PATCH /applications/{uuid}/envs.
# The element shape of docker_compose_domains is not documented; if the API rejects it
# the domain is set in the panel instead. Failures print the API response.
set -euo pipefail
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

load_env
require_root
require_api
require_vars APP_GIT_REPO APP_DB_NAME
[[ -f "$APP_ENV_FILE" ]] || die "$APP_ENV_FILE not found. Copy config/app.env.example to config/app.env and fill it in."

server_uuid="$(state_get server_uuid)"
[[ -n "$server_uuid" ]] || die "no server registered; run make add-server first"

declare -A appenv
declare -a keys

read_app_env() {
	local line key val
	while IFS= read -r line || [[ -n "$line" ]]; do
		[[ -z "$line" || "$line" == \#* ]] && continue
		key="${line%%=*}"
		val="${line#*=}"
		appenv["$key"]="$val"
		keys+=("$key")
	done < "$APP_ENV_FILE"
}

ensure_secret_key() {
	mkdir -p "$SECRETS_DIR"
	chmod 700 "$SECRETS_DIR"
	if [[ ! -s "$SECRETS_DIR/secret_key" ]]; then
		openssl rand -hex 32 > "$SECRETS_DIR/secret_key"
		chmod 600 "$SECRETS_DIR/secret_key"
		info "generated SECRET_KEY (stored in $SECRETS_DIR/secret_key, reused on every run)"
	fi
}

resolve_app_env() {
	appenv[DB_NAME]="$APP_DB_NAME"
	appenv[APP_HOST_PORT]="$APP_HOST_PORT"
	if [[ -z "${appenv[DB_PASSWORD]:-}" && -n "${DB_PASSWORD_FILE:-}" ]]; then
		[[ -r "$DB_PASSWORD_FILE" ]] || die "DB_PASSWORD_FILE is not readable: $DB_PASSWORD_FILE"
		appenv[DB_PASSWORD]="$(head -n1 "$DB_PASSWORD_FILE")"
	fi
	[[ -n "${appenv[DB_PASSWORD]:-}" ]] || die "DB_PASSWORD is empty: set it in $APP_ENV_FILE or set DB_PASSWORD_FILE in .env"
	if [[ -z "${appenv[SECRET_KEY]:-}" ]]; then
		ensure_secret_key
		appenv[SECRET_KEY]="$(cat "$SECRETS_DIR/secret_key")"
	fi
	if [[ "$ALLOW_DEFAULT_ADMIN" != true ]]; then
		if [[ -z "${appenv[ADMIN_PASSWORD]:-}" || "${appenv[ADMIN_PASSWORD]}" == admin ]]; then
			die "ADMIN_PASSWORD is empty or 'admin'. Set a real one, or ALLOW_DEFAULT_ADMIN=true to accept the default."
		fi
	fi
	if [[ "$APPS_SCHEME" == http && "${appenv[SESSION_COOKIE_SECURE]:-false}" == true ]]; then
		die "SESSION_COOKIE_SECURE=true cannot work over http; set it to false or serve https"
	fi
	keys+=(DB_NAME APP_HOST_PORT)
}

upsert_env() {
	local uuid="$1" key="$2" val="$3" body
	body="$(jq -n --arg k "$key" --arg v "$val" '{key:$k, value:$v, is_literal:true}')"
	if ! API_QUIET=1 api POST "/applications/$uuid/envs" "$body" >/dev/null; then
		api PATCH "/applications/$uuid/envs" "$body" >/dev/null
	fi
}

create_application() {
	local domains body path key_uuid
	domains="$(jq -n --arg d "$APPS_SCHEME://$APP_SUBDOMAIN.$APPS_DOMAIN:$APP_WEB_PORT" --arg s "${APP_WEB_SERVICE:-nginx}" '[{name:$s, domain:$d}]')"
	body="$(jq -n --arg p "$project_uuid" --arg s "$server_uuid" --arg e "$COOLIFY_ENVIRONMENT" \
		--arg repo "$APP_GIT_REPO" --arg br "$APP_GIT_BRANCH" --arg n "$APP_NAME" \
		--arg base "$APP_BASE_DIRECTORY" --arg dc "$APP_COMPOSE_FILE" --arg port "$APP_WEB_PORT" \
		'{project_uuid:$p, server_uuid:$s, environment_name:$e, git_repository:$repo, git_branch:$br,
		  build_pack:"dockercompose", ports_exposes:$port, name:$n, base_directory:$base,
		  docker_compose_location:$dc, instant_deploy:false, is_force_https_enabled:false}')"
	path=/applications/public
	if [[ -n "${APP_GIT_DEPLOY_KEY_PATH:-}" ]]; then
		[[ -r "$APP_GIT_DEPLOY_KEY_PATH" ]] || die "deploy key not readable: $APP_GIT_DEPLOY_KEY_PATH"
		key_uuid="$(find_uuid /security/keys "$APP_NAME-deploy-key")"
		if [[ -z "$key_uuid" ]]; then
			key_uuid="$(api POST /security/keys "$(jq -n --arg n "$APP_NAME-deploy-key" --rawfile k "$APP_GIT_DEPLOY_KEY_PATH" \
				'{name:$n, description:"Git deploy key", private_key:$k}')" | jq -r '.uuid')"
		fi
		body="$(jq --arg k "$key_uuid" '. + {private_key_uuid:$k}' <<< "$body")"
		path=/applications/private-deploy-key
	fi
	# With a proxy, try the per-service domain first; fall back to no domain if the API rejects the field.
	if [[ "$TARGET_PROXY_TYPE" == none ]]; then
		api POST "$path" "$body" > /tmp/bootstrap.app.json
	elif API_QUIET=1 api POST "$path" "$(jq --argjson d "$domains" '. + {docker_compose_domains:$d}' <<< "$body")" > /tmp/bootstrap.app.json; then
		:
	else
		warn "API rejected docker_compose_domains; creating the application without a domain (set it in the panel)"
		api POST "$path" "$body" > /tmp/bootstrap.app.json
	fi
	jq -r '.uuid' /tmp/bootstrap.app.json
	rm -f /tmp/bootstrap.app.json
}

read_app_env
resolve_app_env

project_uuid="$(find_uuid /projects "$COOLIFY_PROJECT_NAME")"
if [[ -z "$project_uuid" ]]; then
	project_uuid="$(api POST /projects "$(jq -n --arg n "$COOLIFY_PROJECT_NAME" '{name:$n, description:"Managed by coolify-setup"}')" | jq -r '.uuid')"
	info "project created: $project_uuid"
else
	info "project exists: $project_uuid"
fi
state_set project_uuid "$project_uuid"

app_uuid="$(find_uuid /applications "$APP_NAME")"
if [[ -z "$app_uuid" ]]; then
	app_uuid="$(create_application)"
	info "application created: $app_uuid"
else
	info "application exists: $app_uuid"
fi
state_set app_uuid "$app_uuid"

declare -A seen
for key in "${keys[@]}"; do
	[[ -n "${seen[$key]:-}" ]] && continue
	seen[$key]=1
	if [[ -z "${appenv[$key]:-}" ]]; then
		continue
	fi
	upsert_env "$app_uuid" "$key" "${appenv[$key]}"
	echo "  env set: $key"
done

if [[ "$TARGET_PROXY_TYPE" == none ]]; then
	app_url="http://$TARGET_HOST:$APP_HOST_PORT"
else
	app_url="$APPS_SCHEME://$APP_SUBDOMAIN.$APPS_DOMAIN:$TARGET_PROXY_HTTP_PORT (needs DNS for $APP_SUBDOMAIN.$APPS_DOMAIN -> $TARGET_HOST)"
fi

cat <<EOF

Bootstrap complete.
  application: $app_uuid
  URL:         $app_url

Next steps:
  1. Database, once: cd ~/autobase-postgresql && sudo scripts/setup.sh scripts/config.coolify.env
     (without the argument it targets webapp_demo, not $APP_DB_NAME)
  2. Deploy:                  sudo make deploy
  3. Seed the admin account:  sudo make seed
EOF
