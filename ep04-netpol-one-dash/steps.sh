#!/usr/bin/env bash
# kube tl;dr EP04 — the lab steps, shared by lab.sh (kind) and k3s-lab.sh (k3s).
# Source it after defining k() (runs kubectl against the lab cluster) and after
# sourcing a helper from ../xmas26-common that provides step(), ok() and fail().
# Not run with `set -e` on purpose: the wrong indents in step 4 are supposed to fail.

CLIENTS="shop/api shop/frontend data/api data/frontend"

# probe <namespace/pod>: prints open, blocked, or error(<exit code>)
# pg_isready exit codes: 0 = accepting connections, 2 = no response
probe() {
  local rc=0
  k -n "${1%/*}" exec "${1#*/}" -- pg_isready -q -h db.data -t 3 >/dev/null 2>&1 || rc=$?
  case "$rc" in
    0) echo open ;;
    2) echo blocked ;;
    *) echo "error($rc)" ;;
  esac
}

# expect <state of each client, in the order of CLIENTS>
# Polls instead of a fixed sleep: the network plugin needs a moment to pick up a policy.
expect() {
  local want="$*" got="" client state try
  for try in 1 2 3 4 5 6 7 8 9 10; do
    got=""
    for client in $CLIENTS; do
      state=$(probe "$client")
      got="$got${got:+ }$state"
    done
    [ "$got" = "$want" ] && break
    [ "$try" -lt 10 ] && sleep 3
  done
  # shellcheck disable=SC2086  # split the results into one argument per client
  set -- $got
  for client in $CLIENTS; do
    printf '  %-13s -> db:5432   %s\n' "$client" "$1"
    shift
  done
  [ "$got" = "$want" ] || fail "expected: $want (is NetworkPolicy enforced in this cluster?)"
  ok "as expected"
}

# show_from: how Kubernetes understood the policy, one "From:" block per door
show_from() {
  local doors
  k -n data describe networkpolicy db-allow-api | sed -n '/Allowing ingress/,/Not affecting/p' | sed '$d'
  doors=$(k -n data describe networkpolicy db-allow-api | grep -c '^ *From:')
  echo "From blocks (doors): $doors"
}

run_steps() {
  local f

  step "Set up: database in \"data\", clients in \"shop\" and \"data\""
  k apply -f pods.yaml || fail "could not create the pods"
  k -n data delete networkpolicy db-allow-api --ignore-not-found >/dev/null
  k -n data wait --for=condition=Ready pod --all --timeout=180s || fail "pods in data are not ready"
  k -n shop wait --for=condition=Ready pod --all --timeout=180s || fail "pods in shop are not ready"

  step "1. No policy: no walls, everyone gets in"
  expect open open open open

  step "2. One dash: one door, two checks (AND)"
  k apply -f policy-one-dash.yaml || fail "could not apply policy-one-dash.yaml"
  show_from
  expect open blocked blocked blocked

  step "3. Extra dash: two doors, one check each (OR)"
  diff policy-one-dash.yaml policy-extra-dash.yaml
  k apply -f policy-extra-dash.yaml || fail "could not apply policy-extra-dash.yaml"
  show_from
  expect open open open blocked

  step "4. Wrong indent: rejected (server-side dry run, nothing is stored)"
  for f in policy-too-deep.yaml policy-too-shallow.yaml; do
    if k create --dry-run=server -f "$f"; then fail "$f was accepted"; fi
  done
  ok "both rejected"

  step "5. Drop the dash: only the api pod from shop is left"
  k apply -f policy-one-dash.yaml || fail "could not apply policy-one-dash.yaml"
  expect open blocked blocked blocked
}
