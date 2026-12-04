# Architecture

## Components

```
CONTROL_HOST                                    TARGET_HOST
  coolify, coolify-db, coolify-redis,             coolify-sentinel (metrics agent)
  coolify-realtime, coolify-proxy                 deployed containers: app, nginx (host port 8082)
  panel :8000, realtime :6001, terminal :6002     existing: host nginx :80, Compose nginx :8080
  this repo (scripts, .env, .state, .secrets)     existing: Postgres :5432, HAProxy :5000/:5001
```

Coolify is a control plane over plain Docker. It reaches the target over SSH and issues `docker` commands there. It holds no custom runtime.

## Deploy flow

```
git push -> GitHub (main)
  -> make deploy (API) -> Coolify -> SSH -> target
  -> clone repo -> docker compose build/up (docker-compose.coolify.yml)
  -> nginx published on APP_HOST_PORT -> /api/ -> app:8000 -> Postgres VIP :5000
```

GitHub webhooks cannot reach a LAN host, so deploys are triggered by `make deploy` or by a CI job calling the same API.

## Port map

| Host | Port | Owner | Source |
|---|---|---|---|
| control | 80, 443 | Coolify proxy | fixed by Coolify |
| control | `COOLIFY_PANEL_PORT` (8000), 6001, 6002 | Coolify | `.env` |
| target | `APP_HOST_PORT` (8082) | Coolify-deployed nginx | `.env` |
| target | `TEST_HOST_PORT` (8083) | throwaway test container | `.env` |
| target | 80 | host nginx | existing, unchanged |
| target | 8080 | Compose nginx | existing, unchanged |

## Design decisions

- One clone of this repo, on the control host. The target holds no copy; host-side scripts run there over SSH (`lib-host.sh` is prepended to the script, so scripts must stay self-contained).
- No Coolify proxy on the target (`TARGET_PROXY_TYPE=none`). Coolify's start check opens port 80 and 443 on the server and refuses to start the proxy while either answers, even when the proxy configuration remaps them (upstream issues #2878, #3693, #6234). The target's host nginx holds port 80, so the proxy cannot start there from the panel. Consequences: no domain routing and no DNS needed, the app is reached at `http://TARGET_HOST:APP_HOST_PORT`, and `SESSION_COOKIE_SECURE` stays `false`. `TARGET_PROXY_TYPE=traefik` remains supported for hosts with free 80 and 443.
- The server is registered with `instant_validate=false` and proxy type `none`, so validation cannot start a proxy with default ports.
- Kubernetes is switched, not removed. `k8s-off` disables kubelet (or k3s, microk8s, minikube), stops pod containers, and leaves containerd and Docker running. `teardown-k8s` is a separate destructive opt-in.
- Code is baked into images, not bind-mounted. Coolify resolves relative bind mounts against `/data/coolify/applications/<uuid>` on the target, where the repository files are not available (a first deploy with `../..:/app` failed on exactly this). The backend image is the Kubernetes one (`core/k8s/Dockerfile.app`); the web image (`core/docker/Dockerfile.coolify-web`) is the Kubernetes web image with a server block that proxies to `app:8000`. Each deploy rebuilds both, and `table_core.py` must be committed. The Postgres schema step still reads `WEBAPP_MODULES_DIR` on the target, so that checkout must be on the deployed commit.
- `setup.py` is Compose-only. It drives `docker compose` itself, so Coolify mode replaces its steps: Ansible creates tables, `bootstrap.sh` generates `SECRET_KEY` once, `seed-admin.sh` runs `seed_admin.py` in the container. `table_core.py` must be committed for every module.
- State: `.state/coolify.json` holds Coolify UUIDs, `.secrets/` holds the generated keys. Both are gitignored.
