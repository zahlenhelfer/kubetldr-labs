#!/usr/bin/env bash
# XMAS26 2/5 on k3s — the reindeer-tracker crash loop on a single-node k3s cluster.
# The tracker runs ~30 s, then exits with "FATAL: env ROUTE_API_URL not set" and restarts.
# Needs: see ../xmas26-common/k3s.sh (Linux, sudo, curl, kubectl installed before k3s).
set -uo pipefail
cd "$(dirname "$0")" || exit 1
# shellcheck source=../xmas26-common/k3s.sh
. ../xmas26-common/k3s.sh
ensure_k3s

step "Deploy reindeer-tracker (crashes ~30 s after start: ROUTE_API_URL missing)"
kk create namespace reindeer --dry-run=client -o yaml | kk apply -f -
kk -n reindeer delete deployment reindeer-tracker --ignore-not-found --wait=true
kk -n reindeer wait --for=delete pod -l app=reindeer-tracker --timeout=60s 2>/dev/null || true
kk apply -f reindeer-tracker.yaml

step "Waiting until RESTARTS >= ${MIN_RESTARTS:-3} and the new attempt is running (~2-3 min)"
for _ in $(seq 1 120); do
  r=$(kk -n reindeer get pods -l app=reindeer-tracker -o jsonpath='{.items[0].status.containerStatuses[0].restartCount}' 2>/dev/null)
  run=$(kk -n reindeer get pods -l app=reindeer-tracker -o jsonpath='{.items[0].status.containerStatuses[0].state.running.startedAt}' 2>/dev/null)
  if [ "${r:-0}" -ge "${MIN_RESTARTS:-3}" ] && [ -n "$run" ]; then
    ok "restarts=$r, current attempt running — you have ~30 s for the healthy-looking logs"
    cat <<'MSG'
Work as root with the k3s admin kubeconfig (it stays where it is):
  sudo -i
  export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
  kubectl get pods -n reindeer
  kubectl logs deploy/reindeer-tracker -n reindeer
Task in README.md (section "k3s variant"), check with ./k3s-verify.sh
MSG
    exit 0
  fi
  sleep 2
done
fail "timed out waiting for the crash loop"
