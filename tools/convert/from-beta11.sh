#!/usr/bin/env bash
# Install the new file and process transport once. Normal rebuilds reuse it.
set -euo pipefail
seed=$(command -v "${1:?pass the published beta.11 compiler}")
out=${2:?pass an unused output file}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
"$seed" rebuild compiler/verify/finite.rs.wvl stdlib/lawspec/dialects.rs.wvl \
    compiler/driver/unary.rs.wvl \
    -o "$tmp/base"
"$tmp/base" run tools/convert/transport.rs.wvl > "$tmp/convert"
"$tmp/base" run tools/property/native.rs.wvl > "$tmp/native"
"$tmp/base" run tools/property/direct_clr.rs.wvl > "$tmp/clr"
node tools/convert/frame.cjs "$tmp" "$tmp/first"
"$tmp/first" rebuild -o "$tmp/again"
cmp "$tmp/first" "$tmp/again"
(set -C; cat "$tmp/first" > "$out")
chmod +x "$out"
