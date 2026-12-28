#!/usr/bin/env bash
# kube tl;dr EP06 — build a vendor bundle and the Secret manifest that carries it.
#
#   ./gen-bundle.sh last <dir>    # last version, about 900 KiB: fits into a Secret
#   ./gen-bundle.sh new  <dir>    # new version, about 1.2 MiB: does not fit
#
# Writes <dir>/bundle.tgz and <dir>/vendor-bundle.yaml. Everything in the bundle is fake: a random
# "license", a self-signed certificate, and random bytes instead of a real PDF (random data does not
# compress, just like most PDFs full of images).
set -euo pipefail

case "${1:-}" in
  last) manual_bytes=917000 ;;
  new)  manual_bytes=1240000 ;;
  *) echo "usage: $0 last|new <dir>" >&2; exit 2 ;;
esac
dir=${2:?usage: $0 last|new <dir>}
mkdir -p "$dir"
src=$(mktemp -d)
trap 'rm -rf "$src"' EXIT

head -c 900 /dev/urandom | base64 > "$src/license.key"
openssl req -x509 -newkey rsa:2048 -nodes -days 365 -subj "/CN=app.example.com" \
  -keyout "$src/tls.key" -out "$src/tls.crt" 2>/dev/null
printf 'log_level: info\nport: 8443\n' > "$src/config.yaml"
head -c "$manual_bytes" /dev/urandom > "$src/manual.pdf"

# COPYFILE_DISABLE: no ._ files in the archive on macOS
COPYFILE_DISABLE=1 tar -czf "$dir/bundle.tgz" -C "$src" license.key tls.crt tls.key config.yaml manual.pdf
kubectl create secret generic vendor-bundle --from-file="$dir/bundle.tgz" \
  --dry-run=client -o yaml > "$dir/vendor-bundle.yaml"
