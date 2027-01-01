#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$work/disabled"
export GOWORK=off GOPROXY=off GOTOOLCHAIN=local
d=tests/library
go build -o "$work/oracle" "$d"/oracle/*.go
verify() {
    local area=$1 name=$2 module=$3 mutation=$4 reason=$5
    shift 5
    local test="$d/$area/$name" src="stdlib/$area/$name.rs.wvl"
    local web="$work/$name.mjs" mutant="$work/$name.rs.wvl"
    local law=("$wvl" spec test "$test.lawspec" --engine standalone
        --seed 42 --count 512 --bindings "${test}_bindings.rs.wvl")
    local file target
    for file in "$@"; do law+=(--bindings "$file"); done
    "$wvl" format --check "$src" "${test}_bindings.rs.wvl" "$test.rs.wvl"
    "$wvl" spec fmt --check "$test.lawspec"
    "$wvl" spec check "$test.lawspec"
    "${law[@]}" --bindings "$src"
    sed "$mutation" "$src" >"$mutant"
    if "${law[@]}" --bindings "$mutant" >"$work/failed" 2>&1; then
        echo "Surviving mutation in $name" >&2
        exit 1
    fi
    grep -F "failed law $reason" "$work/failed" || { cat "$work/failed" >&2; exit 1; }
    "$wvl" web "$module" "$@" "$src" -o "$web"
    "$work/oracle" "$name" | node "$d/compare.mjs" "$web" "$module"
    for target in ${WVL_LIBRARY_TARGETS:-js ts go jvm clr beam}; do
        if [[ $("$wvl" run --target "$target" "$@" "$src" "$test.rs.wvl") != 42 ]]; then
            echo "$name failed on $target" >&2
            exit 1
        fi
        echo "$module $target passed"
    done
}
verify text search TextSearch 's/code < 65536/code < 200000/' \
    'The UTF-8 boundary map rejects continuation bytes'
verify text replace TextReplace 's/k > text_len(s)/k >= text_len(s)/' \
    'Empty patterns include the final boundary' stdlib/text/search.rs.wvl
for entry in negative overflow; do
    if "$wvl" run --target js --entry "ReplaceChecks.$entry" \
        stdlib/text/{search,replace}.rs.wvl "$d/text/replace.rs.wvl" \
        >"$work/failed" 2>&1; then
        echo "Unexpected success for $entry" >&2
        exit 1
    fi
    grep -q 'requires failed' "$work/failed" || { cat "$work/failed" >&2; exit 1; }
done
