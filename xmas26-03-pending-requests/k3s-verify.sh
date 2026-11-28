#!/usr/bin/env bash
# XMAS26 3/5 on k3s — toy-painter is scheduled and running
set -uo pipefail
cd "$(dirname "$0")" || exit 1
# shellcheck source=../xmas26-common/k3s.sh
. ../xmas26-common/k3s.sh
if kk -n workshop rollout status deploy/toy-painter --timeout=60s >/dev/null; then
  ok "toy-painter scheduled and running (cpu request: $(kk -n workshop get deploy toy-painter -o jsonpath='{.spec.template.spec.containers[0].resources.requests.cpu}'))"
else
  kk -n workshop get pods; fail "still Pending"
fi
