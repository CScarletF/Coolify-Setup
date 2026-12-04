# coolify-setup

Script-driven install and operation of a Coolify control plane that deploys app-framework to a second host, configured entirely through `.env`. Compose and Coolify deployments can run side by side, and Kubernetes on either host has a reversible on/off switch.

## Topology

```
CONTROL_HOST (srv-deploy-eng)                TARGET_HOST (jenkins)
  this repo, run as root                       Docker (already installed)
  Coolify control plane (panel :8000)  --SSH-> app via Coolify, host port :8082
  Ansible: autobase-postgresql                 host nginx :80 (untouched)
                                               Compose nginx :8080 (untouched)
                                               Postgres/Patroni/HAProxy VIP (untouched)
```

Requirements:

- Ubuntu or Debian on both hosts, root (or passwordless sudo) on the target
- Docker running on the target
- 2 CPU, 2 GB RAM, 30 GB free disk on the control host
- Passwordless sudo for `TARGET_USER` on the target
- Only with `TARGET_PROXY_TYPE=traefik`: free ports 80 and 443 on the target and a name pattern `*.APPS_DOMAIN` resolving to `TARGET_HOST`

## Quick start

Run everything from the repo root on `CONTROL_HOST`.

```
cp .env.example .env                  # fill in; see docs/configuration.md
sudo make preflight                   # read-only checks on both hosts
sudo make k8s-apply                   # optional: apply CONTROL_K8S_MODE / TARGET_K8S_MODE
sudo make install                     # Coolify control plane
```

Manual, once, in the panel (`http://CONTROL_HOST:8000`): Settings -> Advanced -> enable API access; Keys & Tokens -> API tokens -> create a token with read, write and deploy permissions (root if the form makes deploy exclusive); put it in `.env` as `COOLIFY_API_TOKEN`, in single quotes.

```
sudo make prepare-target              # SSH, sudo, preflight, Coolify key
sudo make add-server                  # registers key and server, sets the target proxy type
```

Manual, once, in the panel: Servers -> target -> validate the server.

With the default `TARGET_PROXY_TYPE=none` Coolify runs no proxy on the target and the app is published on `APP_HOST_PORT`. For `traefik`, also run `make proxy-print`, apply the block in the panel, start the proxy, and run `make proxy-verify`. Coolify refuses to start its proxy while port 80 or 443 answers on the target, even with remapped ports.

```
cp config/app.env.example config/app.env      # fill in
(cd ~/autobase-postgresql && sudo scripts/setup.sh scripts/config.coolify.env)   # creates app_framework_coolify
sudo make bootstrap                   # project, application, env vars
sudo make deploy
sudo make seed                        # admin account
sudo make test-install                # deploys a throwaway container and requests it
```

## Switches

| Target | Effect |
|---|---|
| `make k8s-off` / `k8s-on` / `k8s-status` | Stop, start or report Kubernetes. Reversible, data kept. `ROLE=control` or `ROLE=target` limits it to one host. |
| `make k8s-apply` | Apply `CONTROL_K8S_MODE` and `TARGET_K8S_MODE` from `.env`. |
| `make app-compose-on` / `app-compose-off` | Docker Compose deployment on the target. |
| `make app-coolify-on` / `app-coolify-off` | Coolify application, through the API. |
| `make app-status` | Status of both modes. They can run at once. |

`k8s-on` stops the Coolify stack on that host first (`K8S_ON_STOPS_COOLIFY`). Kubernetes and Coolify are not meant to run concurrently on one host.

## Companion changes (other repos)

| File | Repo | Change |
|---|---|---|
| `scripts/setup.sh` | autobase-postgresql | Optional config path argument. |
| `scripts/config.coolify.env.example` | autobase-postgresql | Config for `app_framework_coolify`. Add `scripts/config.*.env` to `.gitignore`. |
| `roles/webapp_postgres/tasks/main.yml`, `order_modules.yml` | autobase-postgresql | Schemas applied in `REFERENCES` dependency order. |
| `scripts/migrate_audit_columns.sh` | autobase-postgresql | Optional config path argument, for databases created before the audit columns were in `schema.sql`. |
| `modules/{assignment,equipment,product,recipe,sale_item}/schema.sql` | app-framework | Audit columns `created_by` and `updated_by` added, matching `_template`, so a database built by `setup.sh` is complete. |
| `core/docker/docker-compose.coolify.yml`, `core/docker/Dockerfile.coolify-web`, `core/docker/Dockerfile.coolify-web.dockerignore`, `core/docker/nginx/coolify.conf` | app-framework | Coolify compose variant with baked images: backend from `core/k8s/Dockerfile.app`, frontend and nginx from `Dockerfile.coolify-web`. `docker-compose.yml` is unchanged. |

## Layout

```
.env.example  Makefile  config/app.env.example
scripts/   lib.sh lib-host.sh run-on.sh preflight.sh k8s-switch.sh teardown-k8s.sh
           coolify-stack.sh install.sh prepare-target.sh configure-proxy.sh
           add-server.sh bootstrap.sh seed-admin.sh app-switch.sh
           test-install.sh backup.sh uninstall.sh
docs/      architecture.md configuration.md operations.md troubleshooting.md
```

## Verification status

- Checked: `bash -n` and `shellcheck` on every script, the SSH quoting helpers against a shim, the dependency ordering against mocked schemas including a cycle.
- Not checked: any call to a live Coolify, the installer, Docker, Kubernetes, or the real hosts.
- API paths and fields were checked against Coolify's published API reference on 2026-11-18; the installer, the control-plane install and `make backup` have run on srv-deploy-eng. `docs/troubleshooting.md` lists what is still unverified, with manual equivalents.

## Documentation

- `docs/architecture.md`: design, port map, flows
- `docs/configuration.md`: every `.env` variable
- `docs/operations.md`: switching, backup, restore, upgrade, removal
- `docs/troubleshooting.md`: unverified assumptions and failure modes
