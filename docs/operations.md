# Operations

All commands run on `CONTROL_HOST` from the repo root as root.

## Kubernetes switch

```
sudo make k8s-off ROLE=control      # stop Kubernetes on one host
sudo make k8s-on ROLE=control       # start it again, stops Coolify on that host first
sudo make k8s-status
```

- `off` disables the kubelet (k3s, microk8s or minikube equivalents), stops pod containers, and records state in `/var/lib/coolify-setup/k8s.state`. containerd and Docker keep running. Cluster data is untouched.
- Stopping Kubernetes on `CONTROL_HOST` stops the API server, so `kubectl` and any K8s test stop working. The target keeps its kubelet separate.
- `on` waits for the node to be Ready (`K8S_READY_TIMEOUT`). On kubeadm it warns about expired certificates; renew with `kubeadm certs renew all`.
- `make teardown-k8s` deletes the cluster. It needs `CONFIRM_TEARDOWN=true` and a reboot afterwards to clear CNI rules.

## Coolify stack on a host

```
sudo make coolify-stop ROLE=target
sudo make coolify-start ROLE=target
sudo make coolify-status
```

`stop` records the running containers and stops managed applications first, then the proxy and core. `start` restores exactly that list.

## Deployment modes

```
sudo make app-compose-on|off        # docker compose on the target
sudo make app-coolify-on|off        # Coolify application, via the API
sudo make app-status
```

- Both can run at once: Compose publishes 8080, the Coolify deployment publishes `APP_HOST_PORT` (8082). With `TARGET_PROXY_TYPE=traefik` Coolify routes through its proxy instead.
- Compose env changes need a full recreate. Use the app repo's `python setup.py`.
- To update the Coolify app: push to GitHub, then `make deploy`. If a module's `table.json` changed, regenerate and commit `table_core.py`; `make test-install` flags a stale one.
- Schema changes: pull the target checkout (`git pull --ff-only` in `TARGET_APP_CHECKOUT`), then `sudo scripts/setup.sh scripts/config.coolify.env` in the Postgres repo.

## Backup and restore

```
sudo make backup
```

Writes `coolify-db-<ts>.sql.gz` and `coolify-config-<ts>.tar.gz` to `BACKUP_PATH`. The config archive holds `APP_KEY` and the SSH keys; keep it off this host. Without `APP_KEY` the database dump cannot be used.

Restore (written from Coolify's layout, not exercised):

```
sudo make coolify-stop ROLE=control
tar xzf coolify-config-<ts>.tar.gz -C /
docker start coolify-db
gunzip -c coolify-db-<ts>.sql.gz | docker exec -i coolify-db psql -U coolify -d coolify
sudo make coolify-start ROLE=control
```

Applications running on the target survive a control-plane outage and restore.

## Upgrade

- Auto-update is off. Pin `COOLIFY_VERSION`, take a backup, then upgrade from the panel or re-run `make install` with the new version.
- After an upgrade with `TARGET_PROXY_TYPE=traefik`, run `make proxy-verify`: a regenerated proxy configuration can drop the moved ports.
- Re-run `make test-install`.

## Removal

```
sudo CONFIRM_UNINSTALL=true make uninstall
```

Takes a backup (unless `SKIP_BACKUP=true`), removes Coolify containers, volumes, the `coolify` network and `COOLIFY_DATA_DIR` on the control host. Docker, Kubernetes and the target are not touched. Delete the target's `coolify-proxy` and deployed containers separately.

## Secrets

- `.secrets/secret_key`: app session key. Changing it logs everyone out.
- `.secrets/coolify_target_key`: Coolify's SSH key. Rotate by deleting it, running `make prepare-target`, then updating the key in the panel.
- `.state/coolify.json`: UUIDs only.
