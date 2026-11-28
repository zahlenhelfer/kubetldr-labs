#!/usr/bin/env bash
# XMAS26 1/5 on k3s — checks root's merged kubeconfig (staging file first, k3s admin file second)
set -uo pipefail
ADMIN=/etc/rancher/k3s/k3s.yaml   # see ../xmas26-common/k3s.sh
STAGING=/root/sleigh-staging.yaml
want=$(sudo kubectl --kubeconfig "$ADMIN" config current-context)
got=$(sudo env KUBECONFIG="$STAGING:$ADMIN" kubectl config current-context)
[ "$got" = "$want" ] || { echo "✘ current context is '$got', expected the k3s context '$want'"; exit 1; }
sudo env KUBECONFIG="$STAGING:$ADMIN" kubectl get pods -n reindeer --no-headers 2>/dev/null | grep -q Running \
  || { echo "✘ no Running pods in reindeer"; exit 1; }
echo "✔ Right file, right context: $got"
