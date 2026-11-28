#!/usr/bin/env bash
# XMAS26 3/5 on k3s — "Pending all night" on a single-node k3s cluster.
# The node offers 4 allocatable CPUs (one workbench = 4 stools); gift-wrapper books all but ~1.2 of them
# and idles, toy-painter asks for 2 -> Pending although `kubectl top nodes` shows the node almost idle.
# Differences to the kind lab: one node instead of three, and the k3s server node is schedulable
# (no control-plane taint), so the event reads "0/1 nodes are available: 1 Insufficient cpu."
# Needs: see ../xmas26-common/k3s.sh, plus a VM with at least 4 vCPUs.
set -uo pipefail
cd "$(dirname "$0")" || exit 1
# shellcheck source=../xmas26-common/k3s.sh
. ../xmas26-common/k3s.sh

NODE_CPUS=4
FREE_TARGET_M=1200   # CPU left after gift-wrapper: 1 CPU fits, 2 CPUs don't
DROPIN=/etc/rancher/k3s/config.yaml.d/90-xmas26-03-workbench.yaml

to_m() { case "$1" in *m) echo "${1%m}" ;; *) echo $(( $1 * 1000 )) ;; esac; }   # "1500m" | "2" -> millicores
booked_m() { to_m "$(kk describe node "$1" | awk '/^Allocated resources:/{f=1} f && $1=="cpu"{print $2; exit}')"; }

host=$(nproc)
[ "$host" -ge "$NODE_CPUS" ] || fail "this lab needs a VM with at least $NODE_CPUS vCPUs (found $host)"
ensure_k3s

reserved=$(( host - NODE_CPUS ))
if [ "$reserved" -gt 0 ]; then
  want=$(printf 'kubelet-arg+:\n  - system-reserved=cpu=%s\n' "$reserved")
  if [ "$(sudo cat "$DROPIN" 2>/dev/null)" != "$want" ]; then
    step "Reserve $reserved of $host CPUs for the system, so the node offers $NODE_CPUS allocatable CPUs"
    sudo mkdir -p "$(dirname "$DROPIN")"
    printf '%s\n' "$want" | sudo tee "$DROPIN" >/dev/null
    sudo systemctl restart k3s
  fi
fi

node=$(kk get nodes -o jsonpath='{.items[0].metadata.name}')
step "Wait until $node offers ${NODE_CPUS} allocatable CPUs"
for _ in $(seq 1 60); do
  a=$(kk get node "$node" -o jsonpath='{.status.allocatable.cpu}' 2>/dev/null)
  [ -n "$a" ] && [ "$(to_m "$a")" -eq $(( NODE_CPUS * 1000 )) ] && break
  sleep 2
done
[ "$(to_m "$(kk get node "$node" -o jsonpath='{.status.allocatable.cpu}')")" -eq $(( NODE_CPUS * 1000 )) ] \
  || fail "$node does not offer ${NODE_CPUS} allocatable CPUs"
kk get nodes -o custom-columns=NODE:.metadata.name,CPU:.status.allocatable.cpu

step "metrics-server (packaged with k3s) must answer kubectl top"
for _ in $(seq 1 60); do kk top nodes >/dev/null 2>&1 && break; sleep 2; done
kk top nodes >/dev/null 2>&1 || fail "kubectl top nodes has no metrics yet — is metrics-server disabled?"

step "Fresh namespace workshop"
kk delete namespace workshop --ignore-not-found --wait=true >/dev/null
kk create namespace workshop

step "gift-wrapper books most of the workbench (and stays idle)"
wrap_m=$(( NODE_CPUS * 1000 - $(booked_m "$node") - FREE_TARGET_M ))
[ "$wrap_m" -gt 0 ] || fail "the node is already booked out — remove other workloads first"
sed "s/__WRAP_CPU__/${wrap_m}m/" gift-wrapper.yaml.tmpl | kk apply -f -
kk -n workshop rollout status ds/gift-wrapper --timeout=120s

step "Deploy toy-painter (requests cpu: 2) and wait for the FailedScheduling event"
kk apply -f toy-painter.yaml
for _ in $(seq 1 30); do
  kk -n workshop get events --field-selector reason=FailedScheduling -o name 2>/dev/null | grep -q . && break
  sleep 2
done
kk -n workshop get pods
cat <<'MSG'

Work as root with the k3s admin kubeconfig (it stays where it is):
  sudo -i
  export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
  kubectl describe pod -n workshop -l app=toy-painter
Task in README.md (section "k3s variant"), check with ./k3s-verify.sh
MSG
