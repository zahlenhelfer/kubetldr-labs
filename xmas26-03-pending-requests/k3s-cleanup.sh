#!/usr/bin/env bash
# XMAS26 3/5 on k3s — remove k3s and the CPU reservation drop-in
set -uo pipefail
cd "$(dirname "$0")" || exit 1
# shellcheck source=../xmas26-common/k3s.sh
. ../xmas26-common/k3s.sh
sudo rm -f /etc/rancher/k3s/config.yaml.d/90-xmas26-03-workbench.yaml
k3s_cleanup
