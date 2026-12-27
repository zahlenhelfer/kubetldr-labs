#!/usr/bin/env bash
# kube tl;dr EP03 — print configmap.yaml: one ConfigMap with a long redirect list.
#
#   ./gen-configmap.sh yesterday > configmap.yaml    # 6716 redirects: kubectl apply still works
#   ./gen-configmap.sh today     > configmap.yaml    # one more line:  kubectl apply fails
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
