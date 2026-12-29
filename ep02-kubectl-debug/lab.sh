#!/usr/bin/env bash
# kube tl;dr EP02 — kubectl debug on a pod without a shell, on a throwaway kind cluster.
set -uo pipefail
cd "$(dirname "$0")" || exit 1
CLUSTER=${CLUSTER:-kubectl-debug}
# shellcheck source=../xmas26-common/cluster.sh
. ../xmas26-common/cluster.sh
# shellcheck source=steps.sh
. ./steps.sh

step "Create a kind cluster ($CLUSTER)"
if ! grep -qx "$CLUSTER" <<<"$(kind get clusters 2>/dev/null)"; then
  kind create cluster --name "$CLUSTER" ${NODE_IMAGE:+--image "$NODE_IMAGE"} --wait 180s || fail "kind create cluster failed"
fi
k() { kubectl --context "kind-$CLUSTER" "$@"; }
load_app_image() { kind load docker-image "$APP_IMAGE" --name "$CLUSTER" || fail "could not load the image into kind"; }

run_steps
step "Done. Clean up with: kind delete cluster --name $CLUSTER"
