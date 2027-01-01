#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
d=tests/verify/quantities
"$wvl" format --check "$d"
cp "$d"/{owned.rs.wvl,Main.idr,compare.mjs,reject.sh} "$tmp/"
# Bool has a concrete payload. The Text fixture instantiates a polymorphic
# witness, so remove that one type application for our concrete proof.
sed 's/ap(ap(ap(f, a), zero), empty)/ap(ap(f, zero), empty)/' \
    tests/verify/conditional_receipt.rs.wvl > "$tmp/observe.rs.wvl"
parts=(stdlib/compiler/bytes.rs.wvl compiler/parser/*.rs.wvl
    compiler/kernel/{term,reduce,infer,replay,vector}.rs.wvl
    "$tmp/observe.rs.wvl")
"$wvl" compile BranchReceipt.main "${parts[@]}" -o "$tmp/replay.cjs"
"$wvl" compile BranchReceipt.observe "${parts[@]}" -o "$tmp/observe.cjs"
sed 's/Text/Bool/g;s/^    insert,/    Rows, combine, insert,/' \
    tests/verify/conditional.rs.wvl > "$tmp/proof.rs.wvl"
# Use the compiler's own length-certified recurrence with this alias.
sed -n '/^fn combine(/,/^}/p' compiler/verify/smt.rs.wvl | \
    sed 's/Words/Rows/g' >>"$tmp/proof.rs.wvl"
cd "$tmp"
sed 's/proves/ensures/' proof.rs.wvl > contract.rs.wvl
sed '/^    proves/,/^    }/d' proof.rs.wvl > plain.rs.wvl
sed 's/if first/if extra/g' proof.rs.wvl > changed.rs.wvl
test "$(node replay.cjs < proof.rs.wvl)" = 222
test "$(node replay.cjs < contract.rs.wvl)" = 111
test "$({ cat proof.rs.wvl; printf '\0'; cat changed.rs.wvl; } | node observe.cjs)" = 42
for mode in proof contract plain; do
    "$wvl" web PickLength "$mode.rs.wvl" -o "$mode.mjs"
    "$wvl" web OwnedSelection "$mode.rs.wvl" owned.rs.wvl -o "$mode-owned.mjs"
done
cmp proof.mjs contract.mjs
cmp proof-owned.mjs contract-owned.mjs
if cmp -s proof.mjs plain.mjs; then echo "missing runtime checks"; exit 1; fi
bash reject.sh
idris2 -Werror --cg node -o oracle Main.idr > build.log 2>&1 || { cat build.log; exit 1; }
if grep -Fq "compiling hole" build.log; then cat build.log; exit 1; fi
node build/exec/oracle > observations
node compare.mjs

reject() {
    sed "$2" owned.rs.wvl > bad.rs.wvl
    if "$wvl" web OwnedSelection proof.rs.wvl bad.rs.wvl -o bad.mjs >log 2>&1; then
        echo "unexpected acceptance of $2" >&2
        exit 1
    fi
    test ! -e bad.mjs
    grep -Fq "$1" log || { cat log; exit 1; }
}
reject 'duplicate linear use' 's/Total_amount(consume(paid))/& + &/'
reject 'unconsumed linear values' 's/Total_amount(consume(paid))/0/'
reject 'expected OwnedSelection.Total' 's/let paid = settle(opened, action);/let paid = opened;/'
reject 'case arms consume different linear values' \
    's/linear(Total(-Pending_amount(consume(ticket))))/linear(Total(0))/'
reject 'non-exhaustive case analysis' \
    '/^        Reverse(),/d; s/consume(ticket)))),/consume(ticket))))/'
reject 'invalid consume' 's/metric(xs) + metric(xs)/consume(xs)/'
reject 'unknown value' 's/metric(xs) + metric(xs)/result/'
reject 'unexpected character' 's/metric(xs) + metric(xs)/?missing/'
sed 's/Rows_len(xs) + 1/Rows_len(xs) + 2/' proof.rs.wvl > off.rs.wvl
test "$(node replay.cjs < off.rs.wvl)" = 122
if "$wvl" web PickLength off.rs.wvl -o bad.mjs >log 2>&1; then exit 1; fi
grep -Fq 'vector length proof failed' log
test ! -e bad.mjs

# The same recursive call without cursor advancement cannot be certified.
sed 's/i + 1/i/' proof.rs.wvl > loop.rs.wvl
if "$wvl" web PickLength loop.rs.wvl -o loop.mjs >log 2>&1; then exit 1; fi
grep -Fq 'unsupported proof fragment' log
test ! -e loop.mjs
# Distinguish length evidence from the actual values delivered.
sed 's/Rows_push(xs, x)/Rows_push(xs, !x)/' plain.rs.wvl > altered.rs.wvl
"$wvl" web PickLength altered.rs.wvl -o altered.mjs
mv altered.mjs plain.mjs
if node compare.mjs >log 2>&1; then echo "missed flipped bit"; exit 1; fi
grep -Fq 'different observation' log
echo 'Vector proof replay, ownership and rejection controls passed'
