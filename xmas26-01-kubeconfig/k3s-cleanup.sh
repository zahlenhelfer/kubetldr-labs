#!/usr/bin/env bash
# XMAS26 1/5 on k3s — remove k3s and the staging kubeconfig
set -uo pipefail
cd "$(dirname "$0")" || exit 1
# shellcheck source=../xmas26-common/k3s.sh
. ../xmas26-common/k3s.sh
sudo rm -f /root/sleigh-staging.yaml
k3s_cleanup
