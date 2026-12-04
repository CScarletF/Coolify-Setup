#!/usr/bin/env bash
# scripts/k8s-switch.sh -- reversible Kubernetes on/off switch for one host.
# ACTION=off|on|status (env var, or first argument when run locally).
# Cluster data on disk is never touched. containerd and Docker stay running,
# because Coolify and Kubernetes may share them.
set -euo pipefail
if [[ -n "${BASH_SOURCE[0]:-}" ]]; then
	# shellcheck source=lib-host.sh
	source "$(dirname "${BASH_SOURCE[0]}")/lib-host.sh"
fi

ACTION="${ACTION:-${1:-status}}"
ROLE="${ROLE:-control}"
K8S_READY_TIMEOUT="${K8S_READY_TIMEOUT:-300}"
K8S_ON_STOPS_COOLIFY="${K8S_ON_STOPS_COOLIFY:-true}"
STATE_DIR=/var/lib/coolify-setup
STATE_FILE="$STATE_DIR/k8s.state"

stop_pods() {
	local ep pods ids
	if have crictl && ep="$(crictl_endpoint)"; then
		pods="$(crictl --runtime-endpoint "$ep" pods --state Ready -q 2>/dev/null || true)"
		if [[ -n "$pods" ]]; then
			# shellcheck disable=SC2086
			crictl --runtime-endpoint "$ep" stopp $pods >/dev/null
		fi
	elif have docker; then
		ids="$(docker ps -q --filter name=k8s_)"
		if [[ -n "$ids" ]]; then
			# shellcheck disable=SC2086
			docker stop $ids >/dev/null
		fi
	else
		warn "no crictl or docker found; pod containers were not stopped"
	fi
}

count_pods() {
	local ep
	if have crictl && ep="$(crictl_endpoint)"; then
		crictl --runtime-endpoint "$ep" ps -q 2>/dev/null | wc -l
	elif have docker; then
		docker ps -q --filter name=k8s_ | wc -l
	else
		echo 0
	fi
}

node_ready() {
	local node
	node="$(hostname | tr 'A-Z' 'a-z')"
	case "$1" in
		kubeadm)
			if [[ -f /etc/kubernetes/admin.conf ]] && have kubectl; then
				[[ "$(kubectl --kubeconfig /etc/kubernetes/admin.conf get node "$node" --no-headers 2>/dev/null | awk '{print $2}')" == Ready ]]
			else
				unit_active kubelet
			fi
			;;
		k3s)
			[[ "$(k3s kubectl get node "$node" --no-headers 2>/dev/null | awk '{print $2}')" == Ready ]]
			;;
		k3s-agent)
			unit_active k3s-agent
			;;
		microk8s)
			microk8s status --wait-ready --timeout 5 >/dev/null 2>&1
			;;
		minikube)
			minikube status >/dev/null 2>&1
			;;
		*)
			return 1
			;;
	esac
}

do_off() {
	local distro
	distro="$(detect_k8s)"
	if [[ "$distro" == none ]]; then
		info "no Kubernetes detected; nothing to do"
		return 0
	fi
	mkdir -p "$STATE_DIR"
	printf 'distro=%s\n' "$distro" > "$STATE_FILE"
	info "stopping Kubernetes ($distro)"
	case "$distro" in
		kubeadm)
			systemctl disable --now kubelet
			stop_pods
			;;
		k3s)
			systemctl disable --now k3s
			if have k3s-killall.sh; then
				k3s-killall.sh
			fi
			;;
		k3s-agent)
			systemctl disable --now k3s-agent
			if have k3s-killall.sh; then
				k3s-killall.sh
			fi
			;;
		microk8s)
			microk8s stop
			snap stop --disable microk8s
			;;
		minikube)
			minikube stop --all
			;;
	esac
	info "Kubernetes containers still running: $(count_pods)"
	info "state saved to $STATE_FILE; undo with ACTION=on"
}

do_on() {
	local distro="" waited=0 out
	if [[ -f "$STATE_FILE" ]]; then
		distro="$(sed -n 's/^distro=//p' "$STATE_FILE")"
	fi
	if [[ -z "$distro" ]]; then
		distro="$(detect_k8s)"
	fi
	if [[ "$distro" == none ]]; then
		info "no Kubernetes detected; nothing to do"
		return 0
	fi
	if [[ "$K8S_ON_STOPS_COOLIFY" == true ]]; then
		info "stopping the Coolify stack on this host before starting Kubernetes"
		coolify_stop_local
	fi
	info "starting Kubernetes ($distro)"
	case "$distro" in
		kubeadm)
			systemctl enable --now kubelet
			;;
		k3s)
			systemctl enable --now k3s
			;;
		k3s-agent)
			systemctl enable --now k3s-agent
			;;
		microk8s)
			snap start --enable microk8s
			;;
		minikube)
			minikube start
			;;
	esac
	until node_ready "$distro"; do
		if [[ $waited -ge $K8S_READY_TIMEOUT ]]; then
			warn "node not Ready after ${K8S_READY_TIMEOUT}s; check journalctl -u kubelet"
			return 1
		fi
		sleep 5
		waited=$((waited + 5))
	done
	info "node Ready after ${waited}s"
	if [[ "$distro" == kubeadm ]] && have kubeadm && [[ -f /etc/kubernetes/admin.conf ]]; then
		out="$(kubeadm certs check-expiration 2>&1 || true)"
		if [[ "$out" == *invalid* ]]; then
			warn "expired kubeadm certificates found; run kubeadm certs renew all and restart kubelet"
		fi
	fi
}

do_status() {
	local distro
	distro="$(detect_k8s)"
	echo "distro: $distro"
	case "$distro" in
		kubeadm) echo "kubelet active: $(unit_active kubelet && echo yes || echo no)" ;;
		k3s) echo "k3s active: $(unit_active k3s && echo yes || echo no)" ;;
		k3s-agent) echo "k3s-agent active: $(unit_active k3s-agent && echo yes || echo no)" ;;
	esac
	if [[ "$distro" != none ]]; then
		echo "containers running: $(count_pods)"
	fi
}

[[ $EUID -eq 0 ]] || die "must run as root"
case "$ACTION" in
	off) do_off ;;
	on) do_on ;;
	status) do_status ;;
	*) die "ACTION must be off, on or status" ;;
esac
