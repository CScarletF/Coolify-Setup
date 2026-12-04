#!/usr/bin/env bash
# scripts/lib-host.sh -- helpers for scripts that run ON a host: locally on the
# control host, or on the target through SSH. Sourced locally, or concatenated
# in front of the script when piped to a remote `bash -s`, so it must stay
# self-contained: no repo paths and no top-level return or exit.

info() {
	echo "INFO: $*"
}

warn() {
	echo "WARN: $*" >&2
}

die() {
	echo "ERROR: $*" >&2
	exit 1
}

have() {
	command -v "$1" >/dev/null 2>&1
}

unit_exists() {
	grep -q "^$1" < <(systemctl list-unit-files "$1" 2>/dev/null)
}

unit_active() {
	systemctl is-active --quiet "$1" 2>/dev/null
}

container_running() {
	[[ -n "$(docker ps --format '{{.Names}}' --filter "name=^$1\$" 2>/dev/null)" ]]
}

# Prints one of: kubeadm k3s k3s-agent microk8s minikube none
detect_k8s() {
	if unit_exists k3s.service; then
		echo k3s
	elif unit_exists k3s-agent.service; then
		echo k3s-agent
	elif have snap && snap list microk8s >/dev/null 2>&1; then
		echo microk8s
	elif unit_exists kubelet.service && [[ -d /etc/kubernetes ]]; then
		echo kubeadm
	elif have docker && grep -qx minikube < <(docker ps -a --format '{{.Names}}' 2>/dev/null); then
		echo minikube
	else
		echo none
	fi
}

# Prints the CRI endpoint crictl should use; returns 1 if none is found.
crictl_endpoint() {
	local sock
	for sock in /run/containerd/containerd.sock /run/cri-dockerd.sock /var/run/cri-dockerd.sock /run/crio/crio.sock; do
		if [[ -S "$sock" ]]; then
			echo "unix://$sock"
			return 0
		fi
	done
	return 1
}

port_listeners() {
	ss -H -tlnp "( sport = :$1 )" 2>/dev/null
}

COOLIFY_CORE_CONTAINERS=(coolify coolify-realtime coolify-db coolify-redis coolify-proxy)
COOLIFY_RUNNING_FILE=/var/lib/coolify-setup/coolify.running

# Stops Coolify-managed containers first, then the proxy and core containers,
# and records what was running so coolify_start_local can restore it.
coolify_stop_local() {
	local running c n
	have docker || return 0
	mkdir -p "$(dirname "$COOLIFY_RUNNING_FILE")"
	running="$(docker ps --format '{{.Names}}' --filter label=coolify.managed=true)"
	for c in "${COOLIFY_CORE_CONTAINERS[@]}"; do
		n="$(docker ps --format '{{.Names}}' --filter "name=^${c}\$")"
		if [[ -n "$n" ]]; then
			running+=$'\n'"$n"
		fi
	done
	running="$(printf '%s\n' "$running" | sed '/^$/d' | awk '!seen[$0]++')"
	printf '%s\n' "$running" > "$COOLIFY_RUNNING_FILE"
	if [[ -z "$running" ]]; then
		info "no running Coolify containers"
		return 0
	fi
	# shellcheck disable=SC2086
	docker stop $running
}

# Starts the recorded containers in reverse stop order (core first, apps last).
coolify_start_local() {
	local list
	have docker || return 0
	if [[ ! -s "$COOLIFY_RUNNING_FILE" ]]; then
		warn "no recorded Coolify container list at $COOLIFY_RUNNING_FILE"
		return 0
	fi
	list="$(tac "$COOLIFY_RUNNING_FILE")"
	# shellcheck disable=SC2086
	docker start $list
}
