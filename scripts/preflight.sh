#!/usr/bin/env bash
# scripts/preflight.sh -- read-only host checks. Runs on the host it inspects
# (locally for ROLE=control, over SSH for ROLE=target, see run-on.sh).
# Exits non-zero if any check FAILs; WARN lines never fail the run.
set -uo pipefail
if [[ -n "${BASH_SOURCE[0]:-}" ]]; then
	# shellcheck source=lib-host.sh
	source "$(dirname "${BASH_SOURCE[0]}")/lib-host.sh"
fi

ROLE="${ROLE:-control}"
COOLIFY_PANEL_PORT="${COOLIFY_PANEL_PORT:-8000}"
TARGET_PROXY_TYPE="${TARGET_PROXY_TYPE:-none}"
APP_HOST_PORT="${APP_HOST_PORT:-8082}"
TEST_HOST_PORT="${TEST_HOST_PORT:-8083}"
TARGET_PROXY_HTTP_PORT="${TARGET_PROXY_HTTP_PORT:-8081}"
TARGET_PROXY_HTTPS_PORT="${TARGET_PROXY_HTTPS_PORT:-8444}"
TARGET_PROXY_DASHBOARD_PORT="${TARGET_PROXY_DASHBOARD_PORT:-}"
DOCKER_ADDRESS_POOL_BASE="${DOCKER_ADDRESS_POOL_BASE:-}"
K8S_POD_CIDR="${K8S_POD_CIDR:-10.244.0.0/16}"
K8S_SERVICE_CIDR="${K8S_SERVICE_CIDR:-10.96.0.0/12}"
PREFLIGHT_MIN_RAM_MB="${PREFLIGHT_MIN_RAM_MB:-2048}"
PREFLIGHT_MIN_DISK_GB="${PREFLIGHT_MIN_DISK_GB:-30}"
FAILS=0
WARNS=0

pass() {
	echo "PASS: $*"
}

note() {
	echo "WARN: $*"
	WARNS=$((WARNS + 1))
}

bad() {
	echo "FAIL: $*"
	FAILS=$((FAILS + 1))
}

check_port() {
	local port="$1" label="$2" level="${3:-fail}" listeners owner=""
	[[ -n "$port" ]] || return 0
	listeners="$(port_listeners "$port")"
	if [[ -z "$listeners" ]]; then
		pass "port $port free ($label)"
		return 0
	fi
	if have docker; then
		# publish= also matches ports that docker ps prints as ranges (6001-6002->6001-6002)
		owner="$(docker ps --filter "publish=$port" --format '{{.Names}}' 2>/dev/null | awk '/^coolify/ {print; exit}')"
	fi
	if [[ -n "$owner" ]]; then
		pass "port $port held by $owner ($label)"
	elif [[ "$level" == warn ]]; then
		note "port $port in use ($label): $(echo "$listeners" | head -n1)"
	else
		bad "port $port in use ($label): $(echo "$listeners" | head -n1)"
	fi
}

check_app_port() {
	local port="$1" owner
	[[ -n "$port" ]] || return 0
	if [[ -z "$(port_listeners "$port")" ]]; then
		pass "port $port free (app host port)"
		return 0
	fi
	owner="$(docker ps --filter "publish=$port" --format '{{.Names}}' 2>/dev/null | head -n1)"
	# Coolify names compose containers <service>-<application uuid>-<timestamp>
	if [[ "$owner" =~ ^[a-z0-9_-]+-[a-z0-9]{24}-[0-9T]+$ ]]; then
		pass "port $port held by the Coolify-deployed container $owner"
	else
		bad "port $port (APP_HOST_PORT) is held by ${owner:-another process}, not by a Coolify deployment; set APP_HOST_PORT to a free port"
	fi
}

cidr_overlap() {
	python3 -c 'import ipaddress,sys; a=ipaddress.ip_network(sys.argv[1], strict=False); b=ipaddress.ip_network(sys.argv[2], strict=False); sys.exit(0 if a.overlaps(b) else 1)' "$1" "$2" 2>/dev/null
}

docker_pool_bases() {
	if [[ -n "$DOCKER_ADDRESS_POOL_BASE" ]]; then
		echo "$DOCKER_ADDRESS_POOL_BASE"
	elif [[ -r /etc/docker/daemon.json ]] && have python3; then
		python3 -c 'import json;print(" ".join(p.get("base","") for p in json.load(open("/etc/docker/daemon.json")).get("default-address-pools",[])))' 2>/dev/null || true
	fi
}

k8s_active() {
	case "$1" in
		kubeadm) unit_active kubelet ;;
		k3s) unit_active k3s ;;
		k3s-agent) unit_active k3s-agent ;;
		microk8s) unit_active snap.microk8s.daemon-kubelite ;;
		minikube) have docker && container_running minikube ;;
		*) return 1 ;;
	esac
}

echo "== preflight: role=$ROLE =="

# --- system -----------------------------------------------------------------
if [[ $EUID -eq 0 ]]; then
	pass "running as root"
else
	bad "not running as root"
fi

if [[ -r /etc/os-release ]]; then
	os_id="$(. /etc/os-release && echo "${ID:-unknown}")"
	os_name="$(. /etc/os-release && echo "${PRETTY_NAME:-$os_id}")"
	case "$os_id" in
		ubuntu|debian) pass "OS: $os_name" ;;
		*) note "OS $os_name is not Debian or Ubuntu; installer support is unverified" ;;
	esac
fi

ram_mb="$(awk '/^MemTotal:/ {print int($2 / 1024)}' /proc/meminfo)"
if [[ "$ROLE" == control ]]; then
	if [[ "$ram_mb" -ge "$PREFLIGHT_MIN_RAM_MB" ]]; then
		pass "RAM ${ram_mb} MB (min $PREFLIGHT_MIN_RAM_MB)"
	else
		bad "RAM ${ram_mb} MB below minimum $PREFLIGHT_MIN_RAM_MB"
	fi
	disk_gb="$(df -BG --output=avail / | tail -n1 | tr -dc '0-9')"
	if [[ "$disk_gb" -ge "$PREFLIGHT_MIN_DISK_GB" ]]; then
		pass "free disk ${disk_gb} GB on / (min $PREFLIGHT_MIN_DISK_GB)"
	else
		bad "free disk ${disk_gb} GB on / below minimum $PREFLIGHT_MIN_DISK_GB"
	fi
else
	if [[ "$ram_mb" -ge 1024 ]]; then
		pass "RAM ${ram_mb} MB"
	else
		note "RAM ${ram_mb} MB is low for a deploy target"
	fi
fi

# --- tooling ----------------------------------------------------------------
if have docker && docker info >/dev/null 2>&1; then
	pass "docker engine reachable"
elif [[ "$ROLE" == control ]]; then
	note "docker not installed or not running; the Coolify installer will install it"
else
	bad "docker not installed or not running on the target"
fi

if [[ "$ROLE" == control ]]; then
	for tool in curl jq openssl python3; do
		if have "$tool"; then
			pass "tool present: $tool"
		else
			note "tool missing: $tool (make install installs it)"
		fi
	done
fi

# --- ports ------------------------------------------------------------------
if [[ "$ROLE" == control ]]; then
	check_port 80 "Coolify proxy http"
	check_port 443 "Coolify proxy https"
	check_port "$COOLIFY_PANEL_PORT" "Coolify panel"
	check_port 6001 "Coolify realtime"
	check_port 6002 "Coolify terminal"
	check_port 8080 "possible proxy dashboard mapping (unverified)" warn
elif [[ "$TARGET_PROXY_TYPE" == traefik ]]; then
	check_port "$TARGET_PROXY_HTTP_PORT" "target proxy http"
	check_port "$TARGET_PROXY_HTTPS_PORT" "target proxy https"
	check_port "$TARGET_PROXY_DASHBOARD_PORT" "target proxy dashboard"
else
	pass "target proxy type is $TARGET_PROXY_TYPE; no proxy ports to check"
	check_app_port "$APP_HOST_PORT"
	check_port "$TEST_HOST_PORT" "installation test host port" warn
fi

# --- kubernetes interaction -------------------------------------------------
distro="$(detect_k8s)"
if [[ "$distro" == none ]]; then
	pass "no Kubernetes detected"
else
	if k8s_active "$distro"; then
		k8s_state=active
		note "Kubernetes ($distro) is active; run make k8s-off ROLE=$ROLE if it conflicts"
	else
		k8s_state=stopped
		pass "Kubernetes ($distro) present but stopped"
	fi
	bases="$(docker_pool_bases)"
	if [[ -z "$bases" ]]; then
		if [[ "$ROLE" == control ]]; then
			note "Docker address pool unknown; set DOCKER_ADDRESS_POOL_BASE outside $K8S_POD_CIDR and $K8S_SERVICE_CIDR (installer default is unverified)"
		fi
	elif ! have python3; then
		note "python3 missing; address pool overlap check skipped"
	else
		for base in $bases; do
			for cidr in "$K8S_POD_CIDR" "$K8S_SERVICE_CIDR"; do
				if cidr_overlap "$base" "$cidr"; then
					if [[ "$k8s_state" == active ]]; then
						bad "Docker pool $base overlaps Kubernetes CIDR $cidr"
					else
						note "Docker pool $base overlaps Kubernetes CIDR $cidr (conflicts once Kubernetes is on)"
					fi
				else
					pass "Docker pool $base does not overlap $cidr"
				fi
			done
		done
	fi
	if [[ -S /run/cri-dockerd.sock || -S /var/run/cri-dockerd.sock ]]; then
		note "Kubernetes uses the Docker runtime (cri-dockerd): Coolify's scheduled cleanup can remove Kubernetes containers; disable it for this server"
	fi
fi

echo "== summary: $FAILS failed, $WARNS warnings =="
[[ $FAILS -eq 0 ]]
