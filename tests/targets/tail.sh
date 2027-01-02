#!/usr/bin/env bash
# Check actual results, stack depth, argument evaluation order, checked
# overflow, re-entry guards and pending postconditions on each backend.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl;; esac
if (( $# )); then shift; fi
if (( ! $# )); then
    set -- js wasm arm64-macos ts go beam jvm clr x86_64-linux
fi
base=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled"
cp "$base/scalar/tail.rs.wvl" "$work/"
cd "$work"
ulimit -c 0
printf '%s\n' 1 2 4 0 4 2 42 > expected
for t in "$@"; do
    "$wvl" run --target "$t" tail.rs.wvl > actual
    diff -u expected actual
    for bad in pre post overflow; do
        if "$wvl" run --target "$t" --entry "Tail.$bad" tail.rs.wvl >log 2>&1; then
            echo "$t accepted $bad" >&2
            exit 1
        fi
        pattern='Wavelet[ _]trap|Wavelet: unreachable'
        case "$bad" in
            pre) pattern="$pattern|requires failed" ;;
            post) pattern="$pattern|ensures failed" ;;
            overflow)
                pattern="$pattern|integer overflow|long overflow"
                pattern="$pattern|arithmetic operation resulted in an overflow"
                ;;
        esac
        if ! grep -Eiq "$pattern" log; then
            cat log >&2
            exit 1
        fi
    done
    echo "$t million-step loop, ordered trace and three failure cases passed"
done
bash "$base/artifacts.sh" "$wvl" --tail "$@"
