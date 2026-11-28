#!/usr/bin/env bash
# XMAS26 4/5 on k3s — the lockdown: egress only to the sleighs (databases), and DNS breaks.
# k3s enforces NetworkPolicies with its embedded controller (kube-router's netpol library), unless the
# server was started with --disable-network-policy (https://docs.k3s.io/networking/networking-services).
# Needs: see ../xmas26-common/k3s.sh (Linux, sudo, curl, kubectl installed before k3s).
set -uo pipefail
cd "$(dirname "$0")" || exit 1
# shellcheck source=../xmas26-common/k3s.sh
. ../xmas26-common/k3s.sh
ensure_k3s

step "Deploy the paddock: reindeer (app) + two sleighs (Postgres)"
kk create namespace paddock --dry-run=client -o yaml | kk apply -f -
kk delete networkpolicy lockdown -n paddock --ignore-not-found >/dev/null
kk apply -f sleigh-yard.yaml
for d in sleigh-db spare-sleigh reindeer; do
  kk -n paddock rollout status "deploy/$d" --timeout=180s
done
k3s_wait_for_log paddock reindeer "sleigh-db ok" 60 || fail "reindeer can't reach sleigh-db even without the lockdown"
kk -n paddock logs deploy/reindeer --tail=1

step "Apply the lockdown NetworkPolicy"
kk apply -f lockdown.yaml
k3s_wait_for_log paddock reindeer "could not translate host name" 60 \
  || fail "DNS still resolves — is the k3s network policy controller disabled (--disable-network-policy)?"
ok "Reproduced."
cat <<'MSG'
Work as root with the k3s admin kubeconfig (it stays where it is):
  sudo -i
  export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
  kubectl logs deploy/reindeer -n paddock --tail=3
Task in README.md (section "k3s variant"), check with ./k3s-verify.sh
MSG
