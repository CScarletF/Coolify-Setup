# coolify-setup -- single entry point. Run from the repo root on CONTROL_HOST as root:
#   sudo make <target> [ROLE=control|target]
# ROLE limits a role-aware target to one host; without it both hosts are used.

SHELL := /bin/bash
S := scripts
ROLE ?=
roles = $(if $(ROLE),$(ROLE),control target)

.PHONY: help preflight k8s-off k8s-on k8s-status k8s-apply teardown-k8s \
	install coolify-start coolify-stop coolify-status prepare-target \
	add-server proxy-print proxy-verify bootstrap deploy seed \
	app-compose-on app-compose-off app-coolify-on app-coolify-off app-status \
	test-install backup uninstall

help: ## list targets
	@awk -F':.*## ' '/^[a-z0-9-]+:.*##/ {printf "%-16s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

preflight: ## read-only checks on both hosts (ROLE= to limit)
	@for r in $(roles); do $(S)/run-on.sh $$r preflight.sh || exit 1; done

k8s-off: ## stop Kubernetes, reversible (ROLE= to limit)
	@for r in $(roles); do $(S)/run-on.sh $$r k8s-switch.sh ACTION=off || exit 1; done

k8s-on: ## start Kubernetes, stops Coolify on that host (ROLE= to limit)
	@for r in $(roles); do $(S)/run-on.sh $$r k8s-switch.sh ACTION=on || exit 1; done

k8s-status: ## report Kubernetes state (ROLE= to limit)
	@for r in $(roles); do $(S)/run-on.sh $$r k8s-switch.sh ACTION=status || exit 1; done

k8s-apply: ## apply CONTROL_K8S_MODE and TARGET_K8S_MODE from .env
	@set -a; . ./.env; set +a; \
	$(S)/run-on.sh control k8s-switch.sh ACTION=$${CONTROL_K8S_MODE:?CONTROL_K8S_MODE not set} && \
	$(S)/run-on.sh target k8s-switch.sh ACTION=$${TARGET_K8S_MODE:?TARGET_K8S_MODE not set}

teardown-k8s: ## DESTRUCTIVE Kubernetes removal, needs CONFIRM_TEARDOWN=true in .env
	@for r in $(roles); do $(S)/run-on.sh $$r teardown-k8s.sh || exit 1; done

install: ## install the Coolify control plane on this host
	@$(S)/install.sh

coolify-start: ## start the recorded Coolify containers (ROLE= to limit)
	@for r in $(roles); do $(S)/run-on.sh $$r coolify-stack.sh ACTION=start || exit 1; done

coolify-stop: ## stop Coolify containers (ROLE= to limit)
	@for r in $(roles); do $(S)/run-on.sh $$r coolify-stack.sh ACTION=stop || exit 1; done

coolify-status: ## list Coolify containers (ROLE= to limit)
	@for r in $(roles); do $(S)/run-on.sh $$r coolify-stack.sh ACTION=status || exit 1; done

prepare-target: ## SSH, sudo, preflight and Coolify key for the target
	@$(S)/prepare-target.sh

add-server: ## register the key and target in Coolify (API)
	@$(S)/add-server.sh

proxy-print: ## traefik mode: print the target proxy ports block
	@$(S)/configure-proxy.sh print

proxy-verify: ## traefik mode: verify the target proxy ports match .env
	@$(S)/configure-proxy.sh verify

bootstrap: ## create project, application and env vars in Coolify (API)
	@$(S)/bootstrap.sh

deploy: ## deploy the Coolify application
	@$(S)/app-switch.sh coolify deploy

seed: ## seed the admin account in the Coolify-deployed container
	@$(S)/seed-admin.sh

app-compose-on: ## start the Docker Compose deployment on the target
	@$(S)/app-switch.sh compose on

app-compose-off: ## stop the Docker Compose deployment on the target
	@$(S)/app-switch.sh compose off

app-coolify-on: ## start the Coolify application
	@$(S)/app-switch.sh coolify on

app-coolify-off: ## stop the Coolify application
	@$(S)/app-switch.sh coolify off

app-status: ## status of both deployment modes
	@$(S)/app-switch.sh compose status; $(S)/app-switch.sh coolify status

test-install: ## end-to-end installation test through Coolify
	@$(S)/test-install.sh

backup: ## back up Coolify DB, APP_KEY and SSH keys
	@$(S)/backup.sh

uninstall: ## remove Coolify from this host, needs CONFIRM_UNINSTALL=true
	@$(S)/uninstall.sh
