# Troubleshooting

## Checked against Coolify's published API reference (2026-11-18)

| Call | Result |
|---|---|
| `GET/POST /security/keys` | Correct path for private keys. `/private-keys` does not exist (HTTP 404). |
| `POST /servers` | Fields `name`, `description`, `ip`, `port`, `user`, `private_key_uuid`, `is_build_server`, `instant_validate`, `proxy_type` (`traefik`, `caddy`, `none`) exist. |
| `PATCH /servers/{uuid}` | Accepts `concurrent_builds` (write). Changing `proxy_type` needs write and deploy. |
| Docker cleanup, Sentinel and proxy settings | Have their own endpoints (`Update Docker cleanup settings`, `Update Sentinel settings`, `Update server proxy`, `Save server proxy configuration`). Not scripted yet; set them in the panel. |
| `POST /applications/public` | Supports `build_pack: dockercompose`, `docker_compose_location`, `base_directory`, `docker_compose_domains`, `is_force_https_enabled`, `instant_deploy`. |
| `POST /applications/private-deploy-key`, `POST /applications/dockerimage` | Exist with the fields the scripts send. |
| `POST /applications/{uuid}/envs`, `PATCH /applications/{uuid}/envs` | Body `key`, `value`, `is_literal` is valid. |
| `POST /applications/{uuid}/start`, `/stop`, `/restart` | POST. `app-switch.sh` falls back to GET for older releases. |
| `/deploy?uuid=` | POST and GET are both documented. `app-switch.sh` tries POST, then GET. |
| Compose location | Coolify joins Base Directory and Compose Location and resolves `build.context` from the base directory, so `../..` is the repository root for builds. Bind-mount sources are different: they resolve against `/data/coolify/applications/<uuid>` on the target, so the compose variant uses no bind mounts. |
| Compose container names | `<service>-<application uuid>-<timestamp>`, as seen in a deployment log. `seed-admin.sh` relies on this. |

## Still unverified

| Assumption | Used by | If wrong |
|---|---|---|
| Installer environment variables and the version argument | `install.sh` | The install on this setup worked. Re-check on version changes. |
| `APP_PORT` in `/data/coolify/source/.env` sets the panel port | `install.sh` | Leave `COOLIFY_PANEL_PORT=8000`. |
| Element shape of `docker_compose_domains` (`{name, domain}`) | `bootstrap.sh` | The API rejects it and `bootstrap.sh` retries without it; set the domain in the panel (service `nginx`, `http://host:80`). |
| `DELETE /applications/{uuid}` query flags `delete_volumes`, `docker_cleanup` | `test-install.sh` | The test app is left behind; delete it in the panel. |
| `PATCH /servers/{uuid}` with `proxy_type: none` | `add-server.sh` | The script warns; set the proxy type in the panel (Servers -> server -> Proxy). |
| The API cannot edit the proxy's port mapping | `configure-proxy.sh` (traefik mode) | If it can, script it; `proxy-verify` stays as the check. |
| Core container names `coolify`, `coolify-db`, `coolify-redis`, `coolify-realtime`, `coolify-proxy`, label `coolify.managed=true` | `coolify-stack.sh`, `backup.sh`, `uninstall.sh` | Adjust `COOLIFY_CORE_CONTAINERS` in `lib-host.sh`. The backup worked with these names. |

## Failure modes

| Symptom | Cause | Fix |
|---|---|---|
| `.env: <text>: command not found` on every make target | `COOLIFY_API_TOKEN` contains `\|` and is not in single quotes | Wrap it: `COOLIFY_API_TOKEN='1\|abc...'`. |
| `could not set proxy type none` warning from `add-server` | Token lacks the deploy permission (proxy_type changes need write and deploy) | Create a token with read, write and deploy (root if deploy is exclusive), or set the proxy type in the panel. |
| API call fails with HTTP 403 `Missing required permissions: write` | Token created with read only | Create a token with read, write and deploy (root if deploy is exclusive in the form), replace it in `.env`, delete the old token. `test-install.sh` needs deploy because it creates the test app with `instant_deploy`. |
| API call fails with HTTP 404 | Wrong path, or API access not enabled | Compare the path with the API reference; enable API access in Settings -> Advanced. |
| Coolify deployment fails at the nginx container, `address already in use` on the app host port | Another container (for example the legacy Compose nginx) publishes `APP_HOST_PORT`. The `app` container can still be up, so `make seed` works while the site is the other stack | `sudo make preflight` fails on the port; set `APP_HOST_PORT` to a free port, then `make bootstrap` and `make deploy`. |
| `setup.sh` run without an argument | It reads `scripts/config.env` and provisions `webapp_demo`, not `app_framework_coolify` | `cd ~/autobase-postgresql && sudo scripts/setup.sh scripts/config.coolify.env` |
| New site shows no data | `app_framework_coolify` is a new database: tables exist, rows do not | Point `APP_DB_NAME` at `webapp_demo`, or copy the data over. |
| `/api/<module>` returns 500, app log says `column <table>.created_by does not exist` | Database built from `schema.sql` files that predate the audit columns | Use the current `schema.sql` files and recreate the database, or run `scripts/migrate_audit_columns.sh scripts/config.coolify.env` in the Postgres repo. |
| Panel error `Port 80 is in use` when starting the proxy | Coolify checks 80 and 443 on the server regardless of remapped ports (upstream #2878, #3693, #6234) | Use `TARGET_PROXY_TYPE=none` on that host. Nothing on the target changes. |
| Deployment fails: `error mounting ".../modules" ... read-only file system` | A bind mount with a relative source escaped Coolify's application directory | Do not bind-mount repository files; the compose variant bakes code into images. Remove leftover containers and empty directories under `/data/coolify` on the target. |
| Secrets appear as build args in the deployment log | Coolify passes every variable to the build (`Added N ARG declarations`) | Mark the secret variables runtime-only in the panel (Environment Variables). |
| Proxy on the target exits right after validation | Ports 80 and 443 in the default config collide with the host nginx | `make proxy-print`, apply the block in the panel, restart the proxy, `make proxy-verify`. |
| Proxy fails to start with a 8080 conflict | Default dashboard mapping, 8080 is the Compose nginx | Leave `TARGET_PROXY_DASHBOARD_PORT` empty and apply the printed block. |
| Application hostname does not resolve (traefik mode) | `*.APPS_DOMAIN` has no DNS record | Wildcard record to `TARGET_HOST` in local DNS, or `/etc/hosts` on the client. |
| Login succeeds but the session is lost | `SESSION_COOKIE_SECURE=true` over http | Set it to false. `bootstrap.sh` refuses the combination. |
| `make bootstrap` stops on `ADMIN_PASSWORD` | Empty or `admin` | Set a real password, or `ALLOW_DEFAULT_ADMIN=true`. |
| Fresh database fails with `relation does not exist` | Old `main.yml` applies schemas in directory order | Use the `order_modules.yml` version of the role. |
| App container exits at boot | A module has no committed `table_core.py` | Generate it with the Compose flow, commit it, redeploy. |
| `make test-install` request returns 404 or no answer | Traefik mode: test hostname not routed. None mode: `TEST_HOST_PORT` not published or in use | Traefik: check the proxy runs and `proxy-verify` passes. None: `sudo ss -tlnp` on the target for `TEST_HOST_PORT`. |
| `make test-install` stays pending, deployment log shows `TLS handshake timeout` | Target cannot reach the registry reliably | Test with `curl https://registry-1.docker.io/v2/` from the target (HTTP 401 is normal); check DNS, MTU and the uplink. Set `TEST_IMAGE` to an image the target can reach. |
| Preflight fails on ports 6001 and 6002 although Coolify owns them | Old preflight did not match ports that Docker prints as a range | Use the current `preflight.sh` (`docker ps --filter publish=`). |
| `k8s-on` times out | kubelet cannot start | `journalctl -u kubelet`; check certificate expiry and swap. |
| Coolify cleanup removed Kubernetes images | Kubernetes shares the Docker runtime (cri-dockerd) | Disable scheduled cleanup for that server in the panel. |
| SSH to the target fails in `prepare-target` | Key or sudo missing | Check `TARGET_SSH_KEY_PATH` and `sudo -n true` as `TARGET_USER`. |
| `PermitRootLogin no` error | Coolify's user is root | Enable `prohibit-password` on the target, or use a sudo user as `TARGET_COOLIFY_USER`. |
