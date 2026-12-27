#!/usr/bin/env bash
# kube tl;dr EP03 — the lab steps, shared by lab.sh (kind) and k3s-lab.sh (k3s).
# Source it after defining k() (runs kubectl against the lab cluster) and after
# sourcing a helper from ../xmas26-common that provides step(), ok() and fail().
# Not run with `set -e` on purpose: some of the applies are supposed to fail.

NS=${NS:-ep03}
LIMIT=262144   # bytes, all annotations of one object together

# copy_size <kind/name>: bytes of the hidden copy, 0 if there is none
copy_size() {
  k -n "$NS" get "$1" -o jsonpath='{.metadata.annotations.kubectl\.kubernetes\.io/last-applied-configuration}' | wc -c | tr -d ' '
}

# data_keys <configmap>: the keys in the live object, sorted
data_keys() {
  # shellcheck disable=SC2016  # $key and $value belong to the Go template
  k -n "$NS" get configmap "$1" -o go-template='{{range $key, $value := .data}}{{$key}} {{end}}'
}

# expect_too_long <command...>: the command has to fail with the annotation error
expect_too_long() {
  local out rc=0
  out=$("$@" 2>&1) || rc=$?
  printf '%s\n' "$out"
  echo "exit code: $rc"
  [ "$rc" -ne 0 ] || fail "this apply was supposed to fail"
  grep -q "metadata.annotations: Too long.*$LIMIT" <<<"$out" || fail "expected the $LIMIT error"
}

# small_config <name> <with|without>: a two-key ConfigMap, with or without the key "debug"
small_config() {
  printf 'apiVersion: v1\nkind: ConfigMap\nmetadata:\n  name: %s\ndata:\n  color: blue\n' "$1"
  if [ "$2" = with ]; then printf '  debug: "on"\n'; fi
}

# delete_a_key <name> <expected keys> [apply flags]: apply with "debug", let someone else add a key,
# then apply without "debug" and compare what is left
delete_a_key() {
  local name=$1 want=$2 got
  shift 2
  small_config "$name" with | k -n "$NS" apply "$@" -f - >/dev/null || fail "could not create $name"
  k -n "$NS" patch configmap "$name" --type merge -p '{"data":{"from-hr":"yes"}}' >/dev/null || fail "could not patch $name"
  if [ "$name" = no-copy ]; then
    k -n "$NS" annotate configmap "$name" kubectl.kubernetes.io/last-applied-configuration- >/dev/null
  fi
  small_config "$name" without | k -n "$NS" apply "$@" -f - >/dev/null 2>&1 || fail "could not apply $name"
  got=$(data_keys "$name")
  printf '  %-12s keys left: %s\n' "$name" "$got"
  [ "$got" = "$want" ] || fail "expected: $want"
}

run_steps() {
  local work size
  work=$(mktemp -d)
  ./gen-web.sh yesterday > "$work/yesterday.yaml" || fail "could not generate web.yaml"
  ./gen-web.sh today > "$work/web.yaml" || fail "could not generate web.yaml"
  k create namespace "$NS" --dry-run=client -o yaml | k apply -f - >/dev/null || fail "could not create namespace $NS"
  k -n "$NS" delete deployment/web configmap/redirects configmap/client-side configmap/no-copy configmap/server-side \
    --ignore-not-found --wait=true >/dev/null

  step "1. Yesterday: kubectl apply works"
  k -n "$NS" apply -f "$work/yesterday.yaml" || fail "yesterday's version was supposed to work"
  ok "applied"

  step "2. Today: one new line, same command"
  diff "$work/yesterday.yaml" "$work/web.yaml"
  expect_too_long k -n "$NS" apply -f "$work/web.yaml"
  echo "annotations in web.yaml: $(grep -c annotations "$work/web.yaml")"
  ok "rejected, although the file has no annotations"

  step "3. The hidden copy: kubectl apply stores your whole manifest in an annotation"
  echo "kubectl describe says:   $(k -n "$NS" describe configmap redirects | grep '^Annotations:')"
  size=$(copy_size configmap/redirects)
  echo "copy on the ConfigMap:   $size bytes (limit: $LIMIT for all annotations together)"
  echo "copy on the Deployment:  $(copy_size deployment/web) bytes"
  [ "$size" -gt 200000 ] || fail "expected a copy of more than 200000 bytes"
  ok "the copy is there, describe just does not show it"

  step "4. What the copy is for: kubectl needs it to know what you deleted"
  echo "  You delete the key \"debug\" from your file, someone else added \"from-hr\"."
  delete_a_key client-side "color from-hr "
  delete_a_key no-copy "color debug from-hr "
  delete_a_key server-side "color from-hr " --server-side
  ok "without the copy, client-side apply forgets to remove \"debug\"; server-side apply needs no copy"

  step "5. The fix: server-side apply"
  k -n "$NS" apply --server-side -f "$work/web.yaml" || fail "server-side apply was supposed to work"
  k -n "$NS" get configmap redirects -o yaml --show-managed-fields | grep -A 8 'managedFields:'
  size=$(copy_size configmap/redirects)
  echo "copy on the ConfigMap:   $size bytes"
  [ "$size" -eq 0 ] || fail "expected the copy to be gone"
  ok "applied, the API server only notes field names"

  step "6. Stay with it: a plain apply on the same object fails again"
  expect_too_long k -n "$NS" apply -f "$work/web.yaml"
  ok "rejected again"

  rm -rf "$work"
}
