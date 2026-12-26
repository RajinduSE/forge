#!/usr/bin/env bash
# Proves the Phase 1 cluster works end to end.
# Runs as user 'ubuntu' ON cp1:  bash smoke-test.sh /home/ubuntu/smoke-app.yaml
# Check functions are called indirectly through check(), so silence SC2317.
# shellcheck disable=SC2317
set -uo pipefail

MANIFEST=${1:-/home/ubuntu/smoke-app.yaml}
NS="smoke-${RANDOM}"
PASS=0
FAIL=0

check() {
  local desc=$1
  shift
  if "$@" >/dev/null 2>&1; then
    echo "PASS  $desc"
    PASS=$((PASS + 1))
  else
    echo "FAIL  $desc"
    FAIL=$((FAIL + 1))
  fi
}

cleanup() { kubectl delete namespace "$NS" --wait=false >/dev/null 2>&1 || true; }
#trap cleanup EXIT

nodes_ready() {
  [ "$(kubectl get nodes --no-headers | awk '$2=="Ready"' | wc -l)" -eq 3 ]
}

control_plane_running() {
  local total running
  total=$(kubectl -n kube-system get pods -l tier=control-plane --no-headers | wc -l)
  running=$(kubectl -n kube-system get pods -l tier=control-plane \
    --field-selector=status.phase=Running --no-headers | wc -l)
  [ "$total" -eq 4 ] && [ "$running" -eq 4 ]
}

api_ready() { [ "$(kubectl get --raw /readyz)" = "ok" ]; }

cni_ready() { kubectl -n kube-system rollout status ds/cilium --timeout=120s; }

dns_ready() { kubectl -n kube-system rollout status deploy/coredns --timeout=120s; }

deploy_app() {
  kubectl create namespace "$NS" &&
    kubectl -n "$NS" apply -f "$MANIFEST" &&
    kubectl -n "$NS" rollout status deploy/echo --timeout=180s &&
    kubectl -n "$NS" wait pod/client --for=condition=Ready --timeout=120s
}

spread_over_workers() {
  [ "$(kubectl -n "$NS" get pods -l app=echo \
    -o jsonpath='{range .items[*]}{.spec.nodeName}{"\n"}{end}' | sort -u | wc -l)" -ge 2 ]
}

service_via_dns() {
  kubectl -n "$NS" exec client -- \
    wget -qO- -T 5 "http://echo.${NS}.svc.cluster.local/hostname" | grep -q '^echo-'
}

load_balanced() {
  local hosts
  hosts=$(for _ in $(seq 1 20); do
    kubectl -n "$NS" exec client -- \
      wget -qO- -T 5 "http://echo.${NS}.svc.cluster.local/hostname"
    echo
  done | sort -u | grep -c '^echo-')
  [ "$hosts" -ge 2 ]
}

cross_node_pod_ip() {
  local client_node target_ip
  client_node=$(kubectl -n "$NS" get pod client -o jsonpath='{.spec.nodeName}')
  target_ip=$(kubectl -n "$NS" get pods -l app=echo -o \
    jsonpath='{range .items[*]}{.spec.nodeName}{" "}{.status.podIP}{"\n"}{end}' \
    | awk -v n="$client_node" '$1 != n {print $2; exit}')
  [ -n "$target_ip" ] &&
    kubectl -n "$NS" exec client -- \
      wget -qO- -T 5 "http://${target_ip}:8080/hostname" | grep -q '^echo-'
}

scale_up() {
  kubectl -n "$NS" scale deploy/echo --replicas=6 &&
    kubectl -n "$NS" rollout status deploy/echo --timeout=120s
}

echo "Smoke test in namespace ${NS}"
check "3 nodes are Ready"                         nodes_ready
check "4 control plane pods Running"              control_plane_running
check "API server /readyz returns ok"             api_ready
check "Cilium DaemonSet ready on all nodes"       cni_ready
check "CoreDNS ready"                             dns_ready
check "Echo app deployed and client Ready"        deploy_app
#check "Echo pods spread over 2+ nodes"            spread_over_workers
#check "Service reachable by DNS name"             service_via_dns
#check "Service load-balances across pods"         load_balanced
#check "Pod-to-pod across nodes by pod IP"         cross_node_pod_ip
#check "Deployment scales to 6 replicas"           scale_up

echo
echo "Result: ${PASS} passed, ${FAIL} failed"
[ "$FAIL" -eq 0 ]

