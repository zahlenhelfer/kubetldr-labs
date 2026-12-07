#!/usr/bin/env bash
# kube tl;dr EP01 — the lab steps, shared by lab.sh (kind) and k3s-lab.sh (k3s).
# Source it after defining k(): a function that runs kubectl against the lab cluster.
# Every step runs in its own namespace "ep01" on a scratch copy of web.yaml.
# Not run with `set -e` on purpose: steps 1 and 6 are supposed to fail.

NS=${NS:-ep01}

step() { printf '\n\033[1;34m### %s\033[0m\n' "$*"; }
note() { printf '\033[2m# %s\033[0m\n' "$*"; }

run_steps() {
  local work f=web.yaml
  work=$(mktemp -d)
  cp web.yaml "$work/" && cd "$work" || return 1   # scratch copy, so error messages say "web.yaml"
  k create namespace "$NS" --dry-run=client -o yaml | k apply -f - >/dev/null
  k -n "$NS" delete deployment web --ignore-not-found --wait=true >/dev/null

  step "1. kubectl create twice -> the second run fails with AlreadyExists"
  k -n "$NS" create -f "$f"
  k -n "$NS" create -f "$f"
  echo "exit code: $?"

  step "2. kubectl apply on an object made by create -> missing-annotation warning"
  k -n "$NS" apply -f "$f"

  step "3. Clean declarative lifecycle: created -> diff -> configured -> unchanged"
  k -n "$NS" delete -f "$f" --wait=true
  k -n "$NS" apply -f "$f"
  sed -i.bak 's/replicas: 2/replicas: 5/' "$f"
  note "web.yaml: replicas 2 -> 5"
  k -n "$NS" diff -f "$f"
  echo "kubectl diff exit code: $? (1 = there are differences)"
  k -n "$NS" apply -f "$f"
  k -n "$NS" apply -f "$f"

  step "4. kubectl's memory: the last-applied-configuration annotation"
  k -n "$NS" get deploy web -o jsonpath='{.metadata.annotations.kubectl\.kubernetes\.io/last-applied-configuration}'
  echo

  step "5. Server-side apply: field managers in managedFields"
  k -n "$NS" apply --server-side -f "$f"
  k -n "$NS" get deploy web -o yaml --show-managed-fields | grep -A1 "manager:"

  step "6. A second field manager wants replicas: 3 -> conflict"
  sed 's/replicas: 5/replicas: 3/' "$f" > web-ci.yaml
  k -n "$NS" apply --server-side --field-manager=ci -f web-ci.yaml
  echo "exit code: $?"
  note "take over on purpose with --force-conflicts, or drop replicas from the ci manifest"

  cd - >/dev/null || return 1
  rm -rf "$work"
}
