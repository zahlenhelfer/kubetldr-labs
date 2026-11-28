#!/usr/bin/env bash
# XMAS26 1/5 on k3s — the same situation as the short, on a single-node k3s cluster:
#   - k3s without its own kubectl symlink, so the upstream kubectl has no idea where the kubeconfig is
#   - a "reindeer" namespace with two pods
#   - /root/sleigh-staging.yaml: a second kubeconfig whose current context points at a cluster that
#     does not exist (192.0.2.10 is a documentation address, RFC 5737; the token is a dummy)
# Needs: Linux (a VM on macOS), sudo, curl, and kubectl installed first:
#   https://kubernetes.io/docs/tasks/tools/install-kubectl-linux/
set -euo pipefail

ADMIN=/etc/rancher/k3s/k3s.yaml
STAGING=/root/sleigh-staging.yaml
step() { printf '\n\033[1;34m### %s\033[0m\n' "$*"; }
fail() { printf '\033[1;31m✘ %s\033[0m\n' "$*"; exit 1; }

[ "$(uname -s)" = Linux ] || fail "k3s needs Linux — on macOS use a VM (e.g. Multipass or Lima)"
command -v kubectl >/dev/null || fail "install kubectl first: https://kubernetes.io/docs/tasks/tools/install-kubectl-linux/"
k() { sudo kubectl --kubeconfig "$ADMIN" "$@"; }
sudo -v   # ask for the sudo password once, before the pipes below

if ! command -v k3s >/dev/null; then
  step "Install k3s without its kubectl symlink (https://docs.k3s.io/quick-start)"
  curl -sfL https://get.k3s.io | INSTALL_K3S_SYMLINK=skip sh -
fi

step "Wait until the node is Ready"
for _ in $(seq 1 60); do
  k get nodes --no-headers 2>/dev/null | grep -qw Ready && break
  sleep 2
done
k get nodes --no-headers | grep -qw Ready || fail "the k3s node did not become Ready"

step "Workload: namespace reindeer with two pods"
k create namespace reindeer --dry-run=client -o yaml | k apply -f -
k -n reindeer create deployment sleigh-bells --image=registry.k8s.io/pause:3.10 --replicas=2 \
  --dry-run=client -o yaml | k apply -f -
k -n reindeer rollout status deploy/sleigh-bells --timeout=120s

step "A second kubeconfig for root that points nowhere: $STAGING"
s() { sudo kubectl --kubeconfig "$STAGING" config "$@" >/dev/null; }
s set-cluster sleigh-staging --server=https://192.0.2.10:6443
s set-credentials staging-user --token=dummy
s set-context sleigh-staging --cluster=sleigh-staging --user=staging-user
s use-context sleigh-staging
sudo chmod 600 "$STAGING"

cat <<MSG

Ready. As your normal user:
  kubectl get pods -n reindeer        # -> localhost:8080 refused
Then fix it as root (task in README.md, section "k3s variant"), and check with ./k3s-verify.sh
MSG
