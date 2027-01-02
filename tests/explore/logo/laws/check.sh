#!/usr/bin/env bash
# Check the real classroom runtime in Chrome, then break one rule at a time.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_REFERENCE="$tmp/none" WVL_STDLIB="$PWD/stdlib"
spec=lessons/explore/specifications/interpreter.py.lawspec
runtime=stdlib/languages/logo.rs.wvl
bindings=tests/explore/logo/laws/bindings.rs.wvl
"$wvl" format --check "$runtime" "$bindings"
"$wvl" spec fmt --check "$spec"
"$wvl" spec check "$spec"

sample() {
    "$wvl" spec test "$spec" --target browser --count 16 --seed 42 \
        --bindings "$bindings" \
        --bindings stdlib/parsing/grammar.rs.wvl \
        --bindings stdlib/parsing/grammar_source.rs.wvl \
        --bindings stdlib/browser/browser.rs.wvl \
        --bindings "$1"
}
sample "$runtime" | tee "$tmp/result"
grep -Fq 'LawSpec passed 4 laws' "$tmp/result"
grep -Fq 'browser seed=42 count=16 passed' "$tmp/result"

reject() {
    sed "$1" "$runtime" >"$tmp/logo.rs.wvl"
    if cmp -s "$runtime" "$tmp/logo.rs.wvl"; then
        echo "Mutation no longer applies to $runtime" >&2
        exit 1
    fi
    if sample "$tmp/logo.rs.wvl" >"$tmp/result" 2>&1; then
        echo "Mutation escaped $2" >&2
        exit 1
    fi
    grep -Fq "Failed law $2" "$tmp/result" || {
        cat "$tmp/result" >&2
        exit 1
    }
    echo "Rejected mutant through $2"
}
reject 's/1664525/1664526/' \
    'Replay seed one without skipping the second draw'
reject 's/push(push(out, a, i), b, i)/push(push(out, b, i), a, i)/' \
    'Together alternates turtles then restores the caller'
