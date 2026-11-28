#!/usr/bin/env bash
# XMAS26 4/5 on k3s — remove k3s
set -uo pipefail
cd "$(dirname "$0")" || exit 1
# shellcheck source=../xmas26-common/k3s.sh
. ../xmas26-common/k3s.sh
k3s_cleanup
