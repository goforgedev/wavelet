#!/usr/bin/env bash
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
src="$(dirname "$0")/error.lawspec"
cp "$src" "$tmp/test.lawspec"
for target in js browser; do
    "$1" spec test "$tmp/test.lawspec" --target "$target" --engine standalone
    sed 's/Repeated Parent != Repeated Child/Repeated Parent = Repeated Child/' \
        "$src" >"$tmp/bad.lawspec"
    if "$1" spec test "$tmp/bad.lawspec" --target "$target" \
        --engine standalone >"$tmp/log" 2>&1; then
        echo 'A constructor lost its payload during equality'
        exit 1
    fi
    grep -Fi 'failed law different payloads' "$tmp/log"
done
