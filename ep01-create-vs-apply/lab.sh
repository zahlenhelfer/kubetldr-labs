#!/usr/bin/env bash
# kube tl;dr EP01 — kubectl create vs. kubectl apply on a throwaway kind cluster.
set -uo pipefail
cd "$(dirname "$0")" || exit 1
CLUSTER=${CLUSTER:-create-vs-apply}
# shellcheck source=steps.sh
. ./steps.sh

step "Create a kind cluster ($CLUSTER)"
kind get clusters 2>/dev/null | grep -qx "$CLUSTER" || kind create cluster --name "$CLUSTER"
k() { kubectl --context "kind-$CLUSTER" "$@"; }

run_steps
step "Done. Clean up with: kind delete cluster --name $CLUSTER"
