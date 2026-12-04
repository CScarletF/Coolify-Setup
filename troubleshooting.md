# Troubleshooting

## Checked against Coolify's published API reference (2026-11-18)

| Call | Result |
|---|---|
| `GET/POST /security/keys` | Correct path for private keys. `/private-keys` does not exist (HTTP 404). |
| `POST /servers` | Fields `name`, `description`, `ip`, `port`, `user`, `private_key_uuid`, `is_build_server`, `instant_validate`, `proxy_type` (`traefik`, `caddy`, `none`) exist. |
| `PATCH /servers/{uuid}` | Accepts `concurrent_builds` among its settings. |
| `POST /applications/public` | Supports `build_pack: dockercompose`, `docker_compose_location`, `base_directory`, `docker_compose_domains`, `is_force_https_enabled`, `instant_deploy`. |
| `POST /applications/private-deploy-key`, `POST /applications/dockerimage` | Exist with the fields the scripts send. |
| `POST /applications/{uuid}/envs`, `PATCH /applications/{uuid}/envs` | Body `key`, `value`, `is_literal` is valid. |
| `POST /applications/{uuid}/start`, `/stop`, `/restart` | POST. `app-switch.sh` falls back to GET for older releases. |
| `/deploy?uuid=` | POST and GET are both documented. `app-switch.sh` tries POST, then GET. |
| Compose location | Coolify joins Base Directory and Compose Location and runs compose in the base directory, so `../..` resolves to the repository root. |

## Still unverified

| Assumption | Used by | If wrong |
|---|---|---|
| Installer environment variables and the version argument | `install.sh` | The install on this setup worked. Re-check on version changes. |
| `APP_PORT` in `/data/coolify/source/.env` sets the panel port | `install.sh` | Leave `COOLIFY_PANEL_PORT=8000`. |
| Element shape of `docker_compose_domains` (`{name, domain}`) | `bootstrap.sh` | The API rejects it and `bootstrap.sh` retries without it; set the domain in the panel (service `nginx`, `http://host:80`). |
| `DELETE /applications/{uuid}` query flags `delete_volumes`, `docker_cleanup` | `test-install.sh` | The test app is left behind; delete it in the panel. |
| The API cannot edit the proxy's port mapping | `configure-proxy.sh` | If it can, script it; `proxy-verify` stays as the check. |
| Core container names `coolify`, `coolify-db`, `coolify-redis`, `coolify-realtime`, `coolify-proxy`, label `coolify.managed=true` | `coolify-stack.sh`, `backup.sh`, `uninstall.sh` | Adjust `COOLIFY_CORE_CONTAINERS` in `lib-host.sh`. The backup worked with these names. |
| Compose containers are named `<service>-<application uuid>-<timestamp>` | `seed-admin.sh` | Set `APP_SEED_CONTAINER` to the container name. |

## Failure modes

| Symptom | Cause | Fix |
|---|---|---|
| `.env: <text>: command not found` on every make target | `COOLIFY_API_TOKEN` contains `\|` and is not in single quotes | Wrap it: `COOLIFY_API_TOKEN='1\|abc...'`. |
| API call fails with HTTP 404 | Wrong path, or API access not enabled | Compare the path with the API reference; enable API access in Settings -> Advanced. |
| Proxy on the target exits right after validation | Ports 80 and 443 in the default config collide with the host nginx | `make proxy-print`, apply the block in the panel, restart the proxy, `make proxy-verify`. |
| Proxy fails to start with a 8080 conflict | Default dashboard mapping, 8080 is the Compose nginx | Leave `TARGET_PROXY_DASHBOARD_PORT` empty and apply the printed block. |
| Application hostname does not resolve | `*.APPS_DOMAIN` has no DNS record | Wildcard record to `TARGET_HOST` in local DNS, or `/etc/hosts` on the client. |
| Login succeeds but the session is lost | `SESSION_COOKIE_SECURE=true` over http | Set it to false. `bootstrap.sh` refuses the combination. |
| `make bootstrap` stops on `ADMIN_PASSWORD` | Empty or `admin` | Set a real password, or `ALLOW_DEFAULT_ADMIN=true`. |
| Fresh database fails with `relation does not exist` | Old `main.yml` applies schemas in directory order | Use the `order_modules.yml` version of the role. |
| App container exits at boot | A module has no committed `table_core.py` | Generate it with the Compose flow, commit it, redeploy. |
| `make test-install` request returns 404 | Test hostname not routed | Check the proxy is running and `proxy-verify` passes. |
| `make test-install` stays pending | Target cannot pull `TEST_IMAGE` | Set `TEST_IMAGE` to an image the target can reach. |
| `k8s-on` times out | kubelet cannot start | `journalctl -u kubelet`; check certificate expiry and swap. |
| Coolify cleanup removed Kubernetes images | Kubernetes shares the Docker runtime (cri-dockerd) | Disable scheduled cleanup for that server in the panel. |
| SSH to the target fails in `prepare-target` | Key or sudo missing | Check `TARGET_SSH_KEY_PATH` and `sudo -n true` as `TARGET_USER`. |
| `PermitRootLogin no` error | Coolify's user is root | Enable `prohibit-password` on the target, or use a sudo user as `TARGET_COOLIFY_USER`. |
