# Shared helpers for lab.sh and scenarios/*.sh. Sourced, not run.
# shellcheck shell=bash

PASS=0; FAIL=0

ok()   { printf '  \033[32m[PASS]\033[0m %s\n' "$*"; PASS=$((PASS+1)); }
bad()  { printf '  \033[31m[FAIL]\033[0m %s\n' "$*"; FAIL=$((FAIL+1)); }
skip() { printf '  \033[33m[SKIP]\033[0m %s\n' "$*"; }
info() { printf '\033[36m>> %s\033[0m\n' "$*"; }
die()  { printf '\033[31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

# expect "description" command args...      -> PASS if the command exits 0
expect() { local d=$1; shift; if "$@" >/dev/null 2>&1; then ok "$d"; else bad "$d"; fi; }
# expect_sh "description" 'shell snippet'   -> PASS if the snippet exits 0
expect_sh() { if bash -c "$2" >/dev/null 2>&1; then ok "$1"; else bad "$1"; fi; }
# eq "description" "$actual" "expected"
eq() { if [[ "$2" == "$3" ]]; then ok "$1"; else bad "$1 (found '$2', expected '$3')"; fi; }
# jqk "description" 'jq filter' <kubectl get args...>   -> PASS if the filter is true
jqk() {
  local d=$1 f=$2; shift 2
  if kubectl get "$@" -o json 2>/dev/null | jq -e "$f" >/dev/null 2>&1; then ok "$d"; else bad "$d"; fi
}

ensure_ns()   { kubectl create ns "$1" --dry-run=client -o yaml | kubectl apply -f - >/dev/null; }
wait_deploy() { kubectl -n "$1" rollout status "deploy/$2" --timeout="${3:-240s}"; }
node_ip()     { kubectl get node "$1" -o jsonpath='{.status.addresses[?(@.type=="InternalIP")].address}'; }
on_node01()   { ssh -o BatchMode=yes -o ConnectTimeout=5 node01 "$@"; }

need_cni() {
  if kubectl get nodes --no-headers 2>/dev/null | grep -q ' NotReady'; then
    die "A node is NotReady. Do Question 11 (install the CNI) first."
  fi
}

# Self-signed TLS secret: tls_secret <ns> <name> <hostname>
tls_secret() {
  local ns=$1 name=$2 host=$3 tmp
  tmp=$(mktemp -d)
  openssl req -x509 -nodes -newkey rsa:2048 -days 365 -subj "/CN=$host" \
    -addext "subjectAltName=DNS:$host" -keyout "$tmp/tls.key" -out "$tmp/tls.crt" 2>/dev/null
  kubectl -n "$ns" create secret tls "$name" --cert="$tmp/tls.crt" --key="$tmp/tls.key" \
    --dry-run=client -o yaml | kubectl apply -f - >/dev/null
  rm -rf "$tmp"
}

# Pinned add-on versions (all verified to download in Dec 2026)
CALICO_VERSION="${CALICO_VERSION:-v3.33.1}"
FLANNEL_VERSION="${FLANNEL_VERSION:-v0.28.11}"
GATEWAY_API_VERSION="${GATEWAY_API_VERSION:-v1.4.1}"
CERT_MANAGER_VERSION="${CERT_MANAGER_VERSION:-v1.22.0}"
LOCAL_PATH_VERSION="${LOCAL_PATH_VERSION:-v0.0.39}"
INGRESS_NGINX_VERSION="${INGRESS_NGINX_VERSION:-controller-v1.15.1}"
METRICS_SERVER_VERSION="${METRICS_SERVER_VERSION:-v0.9.1}"
CRI_DOCKERD_VERSION="${CRI_DOCKERD_VERSION:-0.4.11}"
ARGOCD_CHART_VERSION="${ARGOCD_CHART_VERSION:-7.7.3}"

install_local_path() {
  kubectl get sc local-path >/dev/null 2>&1 && return 0
  info "Installing local-path-provisioner $LOCAL_PATH_VERSION"
  kubectl apply -f "https://raw.githubusercontent.com/rancher/local-path-provisioner/${LOCAL_PATH_VERSION}/deploy/local-path-storage.yaml" >/dev/null
  wait_deploy local-path-storage local-path-provisioner
}

install_ingress_nginx() {
  if ! kubectl get ns ingress-nginx >/dev/null 2>&1; then
    info "Installing ingress-nginx $INGRESS_NGINX_VERSION (NodePort)"
    kubectl apply -f "https://raw.githubusercontent.com/kubernetes/ingress-nginx/${INGRESS_NGINX_VERSION}/deploy/static/provider/baremetal/deploy.yaml" >/dev/null
  fi
  wait_deploy ingress-nginx ingress-nginx-controller
}
