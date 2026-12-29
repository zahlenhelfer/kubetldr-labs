#!/usr/bin/env bash
# kube tl;dr EP02 — kubectl debug on a pod without a shell, on a single-node k3s cluster.
# Needs: Linux (a VM on macOS), sudo, curl, Docker (builds the app image), and the upstream
# kubectl installed BEFORE k3s (see ../xmas26-common/k3s.sh).
# kubectl runs as root with the k3s admin kubeconfig.
set -uo pipefail
cd "$(dirname "$0")" || exit 1
# shellcheck source=../xmas26-common/k3s.sh
. ../xmas26-common/k3s.sh
# shellcheck source=steps.sh
. ./steps.sh
ensure_k3s
k() { kk "$@"; }
load_app_image() { docker save "$APP_IMAGE" | sudo k3s ctr images import - || fail "could not import the image into k3s"; }

run_steps
step "Done. Remove k3s with ./k3s-cleanup.sh"
