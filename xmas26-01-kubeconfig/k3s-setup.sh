#!/usr/bin/env bash
# XMAS26 1/5 on k3s — the same situation as the short, on a single-node k3s cluster:
#   - k3s without its own kubectl symlink, so the upstream kubectl has no idea where the kubeconfig is
#   - a "reindeer" namespace with two pods
#   - /root/sleigh-staging.yaml: a second kubeconfig whose current context points at a cluster that
#     does not exist (192.0.2.10 is a documentation address, RFC 5737; the token is a dummy)
# Needs: see ../xmas26-common/k3s.sh (Linux, sudo, curl, kubectl installed before k3s).
set -uo pipefail

cd "$(dirname "$0")" || exit 1
# shellcheck source=../xmas26-common/k3s.sh
. ../xmas26-common/k3s.sh
STAGING=/root/sleigh-staging.yaml
ensure_k3s

step "Workload: namespace reindeer with two pods"
kk create namespace reindeer --dry-run=client -o yaml | kk apply -f -
kk -n reindeer create deployment sleigh-bells --image=registry.k8s.io/pause:3.10 --replicas=2 \
  --dry-run=client -o yaml | kk apply -f -
kk -n reindeer rollout status deploy/sleigh-bells --timeout=120s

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
