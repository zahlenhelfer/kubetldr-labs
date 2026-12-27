#!/usr/bin/env bash
# kube tl;dr EP03 — print web.yaml: a small Deployment plus a ConfigMap with a long redirect list.
#
#   ./gen-web.sh yesterday > web.yaml    # 6716 redirects: kubectl apply still works
#   ./gen-web.sh today     > web.yaml    # one more line:  kubectl apply fails
#
# The file is generated because it is about 280 KB. 6716 redirects of this length are the most that fit
# in the namespace ep03 (name and namespace are part of the copy, too).
set -euo pipefail
REDIRECTS=6716

case "${1:-}" in
  yesterday|today) ;;
  *) echo "usage: $0 yesterday|today" >&2; exit 2 ;;
esac

cat <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web
spec:
  replicas: 2
  selector:
    matchLabels: {app: web}
  template:
    metadata:
      labels: {app: web}
    spec:
      containers:
      - name: web
        image: nginx:1.27
        volumeMounts:
        - {name: redirects, mountPath: /etc/nginx/redirects}
      volumes:
      - name: redirects
        configMap: {name: redirects}
---
apiVersion: v1
kind: ConfigMap
metadata:
  name: redirects
data:
  redirects.map: |
YAML

awk -v n="$REDIRECTS" 'BEGIN { for (i = 1; i <= n; i++) printf "    /old/product-%05d  /shop/item-%05d;\n", i, i }'
if [ "$1" = today ]; then
  # Longer than the other lines on purpose: the copy is then clearly over the limit,
  # so kubectl drops it when you switch to server-side apply.
  echo "    /campaigns/2027/new-year-sale/landing-page  /shop/sale/2027/new-year?utm_source=old-link&utm_campaign=new-year;"
fi
