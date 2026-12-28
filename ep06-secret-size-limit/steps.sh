#!/usr/bin/env bash
# kube tl;dr EP06 — the lab steps, shared by lab.sh (kind) and k3s-lab.sh (k3s).
# Source it after defining k() (runs kubectl against the lab cluster) and after
# sourcing a helper from ../xmas26-common that provides step(), ok() and fail().
# Not run with `set -e` on purpose: some of the applies are supposed to fail.

NS=${NS:-ep06}
LIMIT=1048576   # bytes, all values in the data of one Secret together, before base64

# file_bytes <file...>: size of all files together
file_bytes() { cat "$@" | wc -c | tr -d ' '; }

# secret_yaml <name> <create secret generic flags...>: manifest on stdout, no cluster needed
secret_yaml() { kubectl create secret generic "$@" --dry-run=client -o yaml; }

# expect_too_long <command...>: the command has to fail with the Secret size error
expect_too_long() {
  local out rc=0
  out=$("$@" 2>&1) || rc=$?
  printf '%s\n' "$out"
  echo "exit code: $rc"
  [ "$rc" -ne 0 ] || fail "this apply was supposed to fail"
  grep -q "data: Too long.*$LIMIT" <<<"$out" || fail "expected the $LIMIT error"
}

# version_of <secret>: changes with every write to the object
version_of() { k -n "$NS" get secret "$1" -o jsonpath='{.metadata.resourceVersion}'; }

run_steps() {
  local work parts bytes b64 before_license before_tls secret
  work=$(mktemp -d)
  parts=$work/parts
  mkdir "$parts"
  ./gen-bundle.sh last "$work/last" || fail "could not build the last bundle"
  ./gen-bundle.sh new "$work/new" || fail "could not build the new bundle"
  k create namespace "$NS" --dry-run=client -o yaml | k apply -f - >/dev/null || fail "could not create namespace $NS"
  k -n "$NS" delete secret/vendor-bundle secret/size-test secret/app-tls secret/app-license configmap/app-config \
    --ignore-not-found --wait=true >/dev/null

  step "1. Last update: the bundle fits into a Secret"
  echo "bundle.tgz: $(file_bytes "$work/last/bundle.tgz") bytes"
  k -n "$NS" apply --server-side -f "$work/last/vendor-bundle.yaml" || fail "the last version was supposed to work"
  ok "applied"

  step "2. This update: same command, bigger bundle"
  echo "bundle.tgz: $(file_bytes "$work/new/bundle.tgz") bytes"
  expect_too_long k -n "$NS" apply --server-side -f "$work/new/vendor-bundle.yaml"
  bytes=$(k -n "$NS" get secret vendor-bundle -o go-template='{{index .data "bundle.tgz" | base64decode | len}}')
  [ "$bytes" = "$(file_bytes "$work/last/bundle.tgz")" ] || fail "expected the last version in the cluster"
  ok "rejected, the last version is still in the cluster"

  step "3. What counts: the bytes before base64, all keys together"
  head -c "$LIMIT" /dev/zero > "$work/fits.bin"
  head -c $((LIMIT + 1)) /dev/zero > "$work/over.bin"
  head -c 600000 /dev/zero > "$work/half.bin"
  b64=$(base64 < "$work/fits.bin" | tr -d '\n' | wc -c | tr -d ' ')
  echo "exactly $LIMIT bytes ($b64 as base64):"
  secret_yaml size-test --from-file="$work/fits.bin" > "$work/fits.yaml"
  k -n "$NS" apply --server-side -f "$work/fits.yaml" || fail "exactly 1 MiB was supposed to work"
  echo "one byte more:"
  secret_yaml size-test --from-file="$work/over.bin" > "$work/over.yaml"
  expect_too_long k -n "$NS" apply --server-side -f "$work/over.yaml"
  echo "two keys with 600000 bytes each:"
  secret_yaml size-test --from-file=a="$work/half.bin" --from-file=b="$work/half.bin" > "$work/two.yaml"
  expect_too_long k -n "$NS" apply --server-side -f "$work/two.yaml"
  k -n "$NS" delete secret size-test >/dev/null
  ok "1 MiB is the limit, base64 does not count"

  step "4. Open the bundle: what is actually secret?"
  tar -xzf "$work/new/bundle.tgz" -C "$parts" || fail "could not open the bundle"
  (cd "$parts" && wc -c ./*)
  bytes=$(file_bytes "$parts/license.key" "$parts/tls.crt" "$parts/tls.key")
  echo "license + certificate + key: $bytes bytes"
  [ "$bytes" -lt 10000 ] || fail "expected less than 10000 secret bytes"
  ok "a few kilobytes, the rest is the manual"

  step "5. The fix: every part gets its own place"
  # Manifests are built as you and only piped to k(), which runs kubectl as root in the k3s variant.
  kubectl create secret tls app-tls --cert="$parts/tls.crt" --key="$parts/tls.key" --dry-run=client -o yaml \
    | k -n "$NS" create -f - || fail "could not create app-tls"
  secret_yaml app-license --from-file="$parts/license.key" | k -n "$NS" create -f - || fail "could not create app-license"
  kubectl create configmap app-config --from-file="$parts/config.yaml" --dry-run=client -o yaml \
    | k -n "$NS" create -f - || fail "could not create app-config"
  k -n "$NS" get secrets,configmaps
  ok "two small Secrets, one ConfigMap, no manual"

  step "6. Bonus: renew the certificate, the license stays untouched"
  before_license=$(version_of app-license)
  before_tls=$(version_of app-tls)
  openssl req -x509 -newkey rsa:2048 -nodes -days 365 -subj "/CN=app.example.com" \
    -keyout "$parts/tls.key" -out "$parts/tls.crt" 2>/dev/null || fail "could not create a new certificate"
  kubectl create secret tls app-tls --cert="$parts/tls.crt" --key="$parts/tls.key" --dry-run=client -o yaml \
    | k -n "$NS" replace -f - || fail "could not replace app-tls"
  for secret in app-tls app-license; do echo "$secret: resourceVersion $(version_of "$secret")"; done
  [ "$(version_of app-tls)" != "$before_tls" ] || fail "app-tls was supposed to change"
  [ "$(version_of app-license)" = "$before_license" ] || fail "app-license was not supposed to change"
  ok "only app-tls has changed"

  rm -rf "$work"
}
