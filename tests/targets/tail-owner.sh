#!/usr/bin/env bash
# An erased linear argument must transfer through a reused frame exactly once.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl;; esac
if (( $# )); then shift; fi
if (( ! $# )); then
    set -- js wasm arm64-macos ts go beam jvm clr x86_64-linux
fi
src=$(cd "$(dirname "$0")/../resources/portable" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled"
cd "$work"
cp "$src/transfer.rs.wvl" .
sed 's/pass(permit, 32)/pass(permit, 1000000)/' "$src/main.rs.wvl" >main.rs.wvl
grep -q 'pass(permit, 1000000)' main.rs.wvl
sed 's/identify(moved) == key/identify(moved) == identify(permit)/' \
    main.rs.wvl >bad.rs.wvl
for target in "$@"; do
    test "$("$wvl" run --target "$target" main.rs.wvl transfer.rs.wvl)" = 42
    if "$wvl" build --target "$target" bad.rs.wvl transfer.rs.wvl \
        -o rejected >log 2>&1; then
        echo "$target accepted duplicate transfer" >&2
        exit 1
    fi
    grep -q 'duplicate linear use' log || { cat log >&2; exit 1; }
    test ! -e rejected
    echo "$target transferred a million times and rejected duplicate use"
done
