#!/usr/bin/env bash
# One production binding for every spelling. A generation check is the
# only change in the failing implementation.
set -euo pipefail
v=$(command -v "${1:-wvl}")
case "$v" in /*) ;; *) v="$PWD/$v";; esac
cd "$(dirname "$0")/../../.."
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
export WVL_REFERENCE="$d/disabled"
pool=stdlib/resources/pool.rs.wvl
protocol=stdlib/resources/pool_protocol.rs.wvl
sed 's/if stamp == generation/if stamp > 0/' "$protocol" >"$d/mutant.rs.wvl"
test -s "$d/mutant.rs.wvl"
if cmp -s "$protocol" "$d/mutant.rs.wvl"; then exit 1; fi
cmp tests/resources/pool/pool.lawspec examples/lawspec/views/canonical/pool.lawspec

sample() {
    "$v" spec test "$1" --bindings tests/resources/pool/bindings.rs.wvl \
        --bindings "$2" --bindings "$pool" --engine standalone --count 512 --seed 42
}

for view in canonical py rs ml ex lisp logo law java; do
    set -- examples/lawspec/views/"$view"/pool.*lawspec
    test "$#" = 1
    echo "$view"
    sample "$1" "$protocol"
    if sample "$1" "$d/mutant.rs.wvl" >"$d/log" 2>&1; then exit 1; fi
    grep -F 'failed law An old generation cannot release the replacement holder' "$d/log"
done
