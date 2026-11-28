#!/usr/bin/env bash
# XMAS26 5/5 on k3s — bring a single-node k3s cluster into the "all green" state the short shows:
#   - the scenarios from 2/5-4/5 (if present) in their FIXED state
#   - the paddock from 4/5 with the fixed lockdown (check 4 needs it; created if missing)
#   - a "sleigh" namespace with a completed Job (shows why the field selector needs both conditions)
# Polls instead of fixed sleeps. Fails if the cluster cannot be green.
# Needs: see ../xmas26-common/k3s.sh (Linux, sudo, curl, kubectl installed before k3s).
set -uo pipefail
cd "$(dirname "$0")" || exit 1
# shellcheck source=../xmas26-common/k3s.sh
. ../xmas26-common/k3s.sh
ensure_k3s

step "Load the sleigh (2 running pods + 1 completed Job)"
kk apply -f sleigh.yaml
kk -n sleigh rollout status deploy/sleigh-nav --timeout=120s
kk -n sleigh wait --for=condition=complete job/load-gifts --timeout=120s

if kk -n reindeer get deploy reindeer-tracker >/dev/null 2>&1; then
  step "Door 2: reindeer-tracker gets its route API (fixed state of 2/5)"
  kk -n reindeer set env deploy/reindeer-tracker ROUTE_API_URL=http://route-api:8080
  kk -n reindeer rollout status deploy/reindeer-tracker --timeout=120s
fi

if kk -n workshop get deploy toy-painter >/dev/null 2>&1; then
  step "Door 3: toy-painter requests one stool (fixed state of 3/5)"
  kk -n workshop set resources deploy/toy-painter --requests=cpu=1
  kk -n workshop rollout status deploy/toy-painter --timeout=120s
fi

step "Door 4: paddock with the second gate open (fixed state of 4/5)"
kk create namespace paddock --dry-run=client -o yaml | kk apply -f -
kk apply -f ../xmas26-04-netpol-dns/sleigh-yard.yaml
kk apply -f ../xmas26-04-netpol-dns/lockdown-fixed.yaml
for d in sleigh-db spare-sleigh reindeer; do
  kk -n paddock rollout status "deploy/$d" --timeout=180s
done
reached=""
for _ in $(seq 1 30); do
  if kk -n paddock exec deploy/reindeer -- pg_isready -q -h sleigh-db -t 3 2>/dev/null; then reached=1; break; fi
  sleep 2
done
[ -n "$reached" ] || fail "the reindeer still can't reach sleigh-db by name"
kk -n paddock exec deploy/reindeer -- pg_isready -h sleigh-db

step "Clear old Warning events (they would expire after 1 h anyway)"
kk delete events -A --field-selector type=Warning >/dev/null

step "Pre-flight: is everything green?"
red=0
# finished pods (phase Succeeded, e.g. k3s' helm-install jobs) may carry retries from their run — not a crash loop
restarts=$(kk get pods -A -o jsonpath='{range .items[*]}{.metadata.namespace}/{.metadata.name}{" "}{.status.phase}{" "}{.status.containerStatuses[*].restartCount}{"\n"}{end}' \
  | awk '$2 != "Succeeded" {s=0; for (i=3; i<=NF; i++) s+=$i; if (s>0) print "  " $1 " restarts=" s}')
if [ -n "$restarts" ]; then echo "✘ pods with restarts:"; echo "$restarts"; red=1; fi
stuck=$(kk get pods -A --field-selector=status.phase!=Running,status.phase!=Succeeded --no-headers 2>/dev/null)
if [ -n "$stuck" ]; then echo "✘ pods neither Running nor Succeeded:"; echo "$stuck"; red=1; fi
warnings=$(kk get events -A --field-selector type=Warning --no-headers 2>/dev/null)
if [ -n "$warnings" ]; then echo "✘ new Warning events:"; echo "$warnings"; red=1; fi
[ "$red" -eq 0 ] || fail "not green. Restart counts can't be reset — for a clean run: ./k3s-cleanup.sh && ./k3s-setup.sh"
ok "All green."
cat <<'MSG'
Run the five checks as root with the k3s admin kubeconfig (it stays where it is):
  sudo -i
  export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
  cd <this folder> && ./preflight.sh
MSG
