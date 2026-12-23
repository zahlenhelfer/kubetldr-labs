#!/usr/bin/env bash
# kube tl;dr EP04 — one dash too many in a NetworkPolicy, on a throwaway kind cluster.
# Needs kind >= v0.24: older versions do not enforce NetworkPolicies.
set -uo pipefail
cd "$(dirname "$0")" || exit 1
CLUSTER=${CLUSTER:-one-dash}
# shellcheck source=../xmas26-common/cluster.sh
. ../xmas26-common/cluster.sh
# shellcheck source=steps.sh
. ./steps.sh
require_kind_netpol

step "Create a kind cluster ($CLUSTER)"
if ! grep -qx "$CLUSTER" <<<"$(kind get clusters 2>/dev/null)"; then
  kind create cluster --name "$CLUSTER" --wait 180s || fail "kind create cluster failed"
fi
k() { kubectl --context "kind-$CLUSTER" "$@"; }

run_steps
step "Done. Clean up with: kind delete cluster --name $CLUSTER"
