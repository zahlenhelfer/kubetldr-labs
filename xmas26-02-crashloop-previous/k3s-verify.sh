#!/usr/bin/env bash
# XMAS26 2/5 on k3s — the tracker syncs, so the crash loop is over (polls the log, no fixed sleep)
set -uo pipefail
cd "$(dirname "$0")" || exit 1
# shellcheck source=../xmas26-common/k3s.sh
. ../xmas26-common/k3s.sh
kk -n reindeer rollout status deploy/reindeer-tracker --timeout=60s >/dev/null || fail "rollout not finished"
for _ in $(seq 1 30); do   # the app needs ~30 s before it talks to the route API
  if kk -n reindeer logs deploy/reindeer-tracker 2>/dev/null | grep -q "sleigh position synced"; then
    ok "reindeer-tracker is syncing — no more restarts"; exit 0
  fi
  sleep 2
done
fail "still no route API configured"
