#!/usr/bin/env bash
# kube tl;dr EP04 — one dash too many in a NetworkPolicy, on a single-node k3s cluster.
# k3s enforces NetworkPolicies unless it was started with --disable-network-policy.
# Needs: Linux (a VM on macOS), sudo, curl, and the upstream kubectl installed BEFORE k3s
# (see ../xmas26-common/k3s.sh). kubectl runs as root with the k3s admin kubeconfig.
set -uo pipefail
cd "$(dirname "$0")" || exit 1
# shellcheck source=../xmas26-common/k3s.sh
. ../xmas26-common/k3s.sh
# shellcheck source=steps.sh
. ./steps.sh
ensure_k3s
k() { kk "$@"; }

run_steps
step "Done. Remove k3s with ./k3s-cleanup.sh"
