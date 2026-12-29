#!/usr/bin/env bash
# kube tl;dr EP02 — the lab steps, shared by lab.sh (kind) and k3s-lab.sh (k3s).
# Source it after defining k() (runs kubectl against the lab cluster) and
# load_app_image() (loads $APP_IMAGE into the cluster), and after sourcing a helper
# from ../xmas26-common that provides step(), ok() and fail().
# Not run with `set -e` on purpose: some commands are supposed to fail.
#
# The debug containers run one command and exit, so the lab needs no terminal input.
# By hand you would use `kubectl debug -it … ` and get a prompt instead.

APP_IMAGE=kubetldr/web:ep02
DEBUG_IMAGE=busybox:1.37
# shellcheck disable=SC2016  # expanded inside the debug container
LOOK='id; ps -o pid,user,args | head -2; ls /proc/1/root/'

build_app_image() {
  command -v docker >/dev/null || fail "this lab needs Docker to build the app image"
  docker build -q -t "$APP_IMAGE" app/ || fail "docker build failed"
}

# debug <namespace> <container name> <kubectl debug flags...>
# Adds an ephemeral container next to "app", waits until it is done, prints its output into $OUT.
debug() {
  local ns=$1 name=$2 state=""
  shift 2
  echo "\$ kubectl debug web --image=$DEBUG_IMAGE --target=app $*"
  if ! OUT=$(k -n "$ns" debug web --image="$DEBUG_IMAGE" --target=app -c "$name" "$@" -- sh -c "$LOOK" 2>&1); then
    echo "$OUT"
    return 1
  fi
  for _ in $(seq 1 60); do
    state=$(k -n "$ns" get pod web -o jsonpath="{.status.ephemeralContainerStatuses[?(@.name==\"$name\")].state.terminated.reason}")
    [ -n "$state" ] && break
    sleep 1
  done
  [ -n "$state" ] || fail "debug container $name did not finish: $(k -n "$ns" get pod web -o jsonpath="{.status.ephemeralContainerStatuses[?(@.name==\"$name\")].state.waiting.message}")"
  OUT=$(k -n "$ns" logs web -c "$name")
  echo "$OUT"
}

run_steps() {
  local got restarts

  step "Set up: build the distroless app, start the pod"
  build_app_image
  load_app_image
  # Ephemeral containers cannot be removed, so every run starts with a fresh pod.
  k delete pod web web-debug --ignore-not-found --wait >/dev/null
  k apply -f web.yaml || fail "could not create the pod"
  k wait --for=condition=Ready pod/web --timeout=180s || fail "pod web is not ready"

  step "1. No hatch: kubectl exec fails"
  if got=$(k exec web -- sh 2>&1); then fail "there is a shell in the image"; fi
  echo "$got"
  grep -q 'executable file not found' <<<"$got" || fail "unexpected error"
  ok "no shell for attackers, and none for you"

  step "2. Dock a debug container: processes and files (profile general)"
  debug default dbg-general --profile=general || fail "kubectl debug failed"
  grep -q '/server' <<<"$OUT" || fail "the app's process is not visible"
  grep -qx 'server' <<<"$OUT" || fail "the app's files are not visible"
  restarts=$(k get pod web -o jsonpath='{.status.containerStatuses[0].restartCount}')
  k get pod web
  [ "$restarts" = 0 ] || fail "the app restarted"
  ok "the app is PID 1, its files are under /proc/1/root, no restart"

  step "3. Root is not enough: the same without SYS_PTRACE (profile baseline)"
  debug default dbg-baseline --profile=baseline || fail "kubectl debug failed"
  grep -q 'Permission denied' <<<"$OUT" || fail "expected: Permission denied"
  ok "processes yes, files no"

  step "4. Least privilege: be the app's user (profile restricted + --custom)"
  debug default dbg-as-app --profile=restricted --custom=debug-as-app.yaml || fail "kubectl debug failed"
  grep -q 'uid=65532' <<<"$OUT" || fail "not running as 65532"
  grep -qx 'server' <<<"$OUT" || fail "the app's files are not visible"
  ok "same user, no capabilities, and the files are readable"

  step "5. Pod Security applies to debug containers too (namespace level: baseline)"
  k apply -f psa-baseline.yaml || fail "could not create the namespace"
  k -n guarded delete pod web --ignore-not-found --wait >/dev/null
  k -n guarded apply -f web.yaml || fail "could not create the pod"
  k -n guarded wait --for=condition=Ready pod/web --timeout=180s || fail "pod web is not ready"
  if debug guarded dbg-general --profile=general; then fail "the general profile was accepted"; fi
  grep -q 'SYS_PTRACE' <<<"$OUT" || fail "rejected, but not because of SYS_PTRACE"
  debug guarded dbg-baseline --profile=baseline || fail "the baseline profile was rejected"
  ok "general is rejected, baseline is admitted"

  step "6. Dock to a copy: --copy-to"
  echo "\$ kubectl debug web --image=$DEBUG_IMAGE --copy-to=web-debug --share-processes --profile=general -- sleep 3600"
  k debug web --image="$DEBUG_IMAGE" --copy-to=web-debug --share-processes --profile=general -- sleep 3600 || fail "copy failed"
  k wait --for=condition=Ready pod/web-debug --timeout=180s || fail "pod web-debug is not ready"
  k get pods --show-labels
  got=$(k get pod web-debug -o jsonpath='{.metadata.labels}')
  [ -z "$got" ] || fail "expected a copy without labels, got: $got"
  ok "the original is untouched, the copy has no labels, so no Service sends traffic to it"

  step "7. The module stays docked: ephemeral containers stay in the pod spec"
  got=$(k get pod web -o jsonpath='{.spec.ephemeralContainers[*].name}')
  echo "$got"
  [ "$got" = "dbg-general dbg-baseline dbg-as-app" ] || fail "unexpected list"
  k delete pod web web-debug --wait >/dev/null
  k delete namespace guarded --wait >/dev/null
  ok "all three are still listed, only deleting the pod gets rid of them"
}
