#!/usr/bin/env bash
# Install the current Node file and browser transport on a verified npm seed.
set -euo pipefail
seed=$(command -v "${1:?pass the published beta.15 compiler}")
out=${2:?pass an unused output file}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
node tools/host/bootstrap.cjs stage-beta15 "$seed" "$tmp/first"
"$tmp/first" rebuild -o "$tmp/current"
"$tmp/current" rebuild -o "$tmp/again"
cmp "$tmp/current" "$tmp/again"
node tools/host/bootstrap.cjs inspect "$tmp/again" >/dev/null
(set -C; cat "$tmp/current" > "$out")
chmod +x "$out"
