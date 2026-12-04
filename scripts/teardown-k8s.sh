#!/usr/bin/env bash
# scripts/teardown-k8s.sh -- DESTRUCTIVE removal of Kubernetes from one host.
# Not needed for the on/off switch (use k8s-switch.sh). Requires CONFIRM_TEARDOWN=true.
# etcd data, manifests and certificates are deleted; this cannot be undone.
set -euo pipefail
if [[ -n "${BASH_SOURCE[0]:-}" ]]; then
	# shellcheck source=lib-host.sh
	source "$(dirname "${BASH_SOURCE[0]}")/lib-host.sh"
fi

CONFIRM_TEARDOWN="${CONFIRM_TEARDOWN:-false}"

[[ $EUID -eq 0 ]] || die "must run as root"
distro="$(detect_k8s)"
if [[ "$distro" == none ]]; then
	info "no Kubernetes detected; nothing to do"
	exit 0
fi
if [[ "$CONFIRM_TEARDOWN" != true ]]; then
	die "refusing to remove Kubernetes ($distro). Set CONFIRM_TEARDOWN=true in .env to proceed."
fi

info "removing Kubernetes ($distro)"
case "$distro" in
	kubeadm)
		kubeadm reset -f
		systemctl disable --now kubelet || true
		rm -rf /etc/cni/net.d /etc/kubernetes /var/lib/etcd /var/lib/kubelet
		;;
	k3s)
		/usr/local/bin/k3s-uninstall.sh
		;;
	k3s-agent)
		/usr/local/bin/k3s-agent-uninstall.sh
		;;
	microk8s)
		snap remove --purge microk8s
		;;
	minikube)
		minikube delete --all --purge
		;;
esac
warn "iptables and IPVS rules left by the CNI are not flushed; reboot this host before installing Coolify"
info "done"
