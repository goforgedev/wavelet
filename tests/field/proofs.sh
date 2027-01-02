#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl;; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_REFERENCE="$tmp/disabled"
cp tests/verify/{flag,other_index}.rs.wvl "$tmp/"
"$wvl" kernelcheck examples/kernel/append.json examples/kernel/involution.json |
    grep -F '"kernel-checked"'
cd "$tmp"
"$wvl" verify --entry CheckedFlag.pick flag.rs.wvl |
    grep -F 'CheckedFlag.pick — kernel-checked'
"$wvl" verify --entry ReadOther.after --vector Items other_index.rs.wvl |
    grep -F 'ReadOther.after — kernel-checked'
sed 's/!denied$/denied/' flag.rs.wvl >wrong.rs.wvl
if "$wvl" verify --entry CheckedFlag.pick wrong.rs.wvl >log 2>&1; then
    echo 'False claim was accepted' >&2
    exit 1
fi
grep -F "proof failed for left=false, right=true" log
