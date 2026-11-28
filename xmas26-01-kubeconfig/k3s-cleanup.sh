#!/usr/bin/env bash
# XMAS26 1/5 on k3s — remove k3s and the staging kubeconfig
set -uo pipefail
[ -x /usr/local/bin/k3s-uninstall.sh ] && sudo /usr/local/bin/k3s-uninstall.sh
sudo rm -f /root/sleigh-staging.yaml
echo "✔ k3s removed"
