#!/usr/bin/env bash
# kube tl;dr EP03 — "Too long: 262144 bytes" and server-side apply, on a throwaway kind cluster.
set -uo pipefail
cd "$(dirname "$0")" || exit 1
CLUSTER=${CLUSTER:-too-long}
# shellcheck source=../xmas26-common/cluster.sh
. ../xmas26-common/cluster.sh
# shellcheck source=steps.sh
. ./steps.sh

step "Create a kind cluster ($CLUSTER)"
if ! grep -qx "$CLUSTER" <<<"$(kind get clusters 2>/dev/null)"; then
  kind create cluster --name "$CLUSTER" --wait 180s || fail "kind create cluster failed"
fi
k() { kubectl --context "kind-$CLUSTER" "$@"; }

run_steps
step "Done. Clean up with: kind delete cluster --name $CLUSTER"
