#!/usr/bin/env bash
# Shared helper for the k3s variants of the XMAS26 labs: one single-node k3s cluster on Linux.
# Source it from a lab script:  . "$(dirname "$0")/../xmas26-common/k3s.sh"
# Needs: Linux (a VM on macOS), sudo, curl, and the upstream kubectl installed BEFORE k3s:
#   https://kubernetes.io/docs/tasks/tools/install-kubectl-linux/
# The admin kubeconfig /etc/rancher/k3s/k3s.yaml grants unrestricted access (system:masters):
# the labs only use it as root on the node and never copy it.

K3S_ADMIN=/etc/rancher/k3s/k3s.yaml

step() { printf '\n\033[1;34m### %s\033[0m\n' "$*"; }
ok()   { printf '\033[1;32m✔ %s\033[0m\n' "$*"; }
fail() { printf '\033[1;31m✘ %s\033[0m\n' "$*"; exit 1; }

# kk <kubectl args>: kubectl as root with the k3s admin kubeconfig
kk() { sudo kubectl --kubeconfig "$K3S_ADMIN" "$@"; }

ensure_k3s() {
  [ "$(uname -s)" = Linux ] || fail "k3s needs Linux — on macOS use a VM (e.g. Multipass or Lima)"
  command -v kubectl >/dev/null || fail "install kubectl first: https://kubernetes.io/docs/tasks/tools/install-kubectl-linux/"
  sudo -v   # ask for the sudo password once, before any pipes
  if ! command -v k3s >/dev/null; then
    step "Install k3s without its kubectl symlink (https://docs.k3s.io/quick-start)"
    curl -sfL https://get.k3s.io | INSTALL_K3S_SYMLINK=skip sh -
  fi
  step "Wait until the k3s node is Ready"
  for _ in $(seq 1 60); do
    kk get nodes --no-headers 2>/dev/null | grep -qw Ready && return 0
    sleep 2
  done
  fail "the k3s node did not become Ready"
}

k3s_cleanup() {
  [ -x /usr/local/bin/k3s-uninstall.sh ] && sudo /usr/local/bin/k3s-uninstall.sh
  ok "k3s removed"
}

# k3s_wait_for_log <namespace> <deployment> <pattern> [timeout-seconds]
# Polls the last log line instead of a fixed sleep.
k3s_wait_for_log() {
  local ns=$1 deploy=$2 pattern=$3 timeout=${4:-60} waited=0
  until kk -n "$ns" logs "deploy/$deploy" --tail=1 2>/dev/null | grep -q "$pattern"; do
    [ "$waited" -ge "$timeout" ] && return 1
    sleep 3; waited=$((waited + 3))
  done
}
