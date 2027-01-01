#!/usr/bin/env bash
# Pass "js" alone for a run without Chrome.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
if (($#)); then shift; fi
if ((!$#)); then set -- js browser; fi
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
unit=tests/verify/projection.lawspec
consumer=tests/verify/projection.rs.wvl
numbers=stdlib/lawspec/numbers.rs.wvl
"$wvl" spec fmt --check "$unit"
"$wvl" spec check "$unit"
"$wvl" spec generate "$unit" --target wavelet -o "$tmp/model.rs.wvl"
# This consumer uses only exports that predate the private contracts.
"$wvl" compile CheckProjection.main "$numbers" "$tmp/model.rs.wvl" \
    "$consumer" -o "$tmp/positive.cjs"
test "$(node "$tmp/positive.cjs")" = 42
for operation in Append Copy; do
    for kind in Int32 UInt32 Bool UInt64; do
        sed -n "/^fn law${operation}_List_$kind(/,/^}/p" "$tmp/model.rs.wvl" > "$tmp/loop"
        test -s "$tmp/loop"
        if [[ "$kind" == UInt64 ]]; then
            grep -Fq 'type List_UInt64 = Vec<Exact>' "$tmp/model.rs.wvl"
            if grep -q 'proves' "$tmp/loop"; then
                echo 'Unsupported Exact payload received a scalar proof' >&2
                exit 1
            fi
        else
            grep -q '^    requires' "$tmp/loop"
            grep -q '^    proves' "$tmp/loop"
        fi
    done
    # Ordinary typechecking would permit this change, but it skips an item.
    sed "/^fn law${operation}_List_Int32(/,/^}/s/i + 1/i + 2/" \
        "$tmp/model.rs.wvl" > "$tmp/skip.rs.wvl"
    if "$wvl" compile CheckProjection.main "$numbers" "$tmp/skip.rs.wvl" \
            "$consumer" -o "$tmp/negative.cjs" > "$tmp/log" 2>&1; then
        echo "Invalid generated $operation unexpectedly compiled" >&2
        exit 1
    fi
    test ! -e "$tmp/negative.cjs"
    grep -Fq 'unsupported proof fragment' "$tmp/log" || { cat "$tmp/log"; exit 1; }
done
cases=("$unit" tests/lawspec/units/{lists,applications,collections}.lawspec
    tests/lawspec/units/{list_models,refutable}.lawspec)
for target do
    for law in "${cases[@]}"; do
        "$wvl" spec test "$law" --target "$target" --count 64 --seed 42
    done
done
echo 'Checked LawSpec list contracts, public model consumer and compound fallback'
