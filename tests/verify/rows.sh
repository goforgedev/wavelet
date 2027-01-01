#!/usr/bin/env bash
# A weakened translation can produce a valid proof of the wrong theorem.
# Replaying only that translation would incorrectly accept the receipt.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl;; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB=$PWD/stdlib WVL_REFERENCE=$tmp/absent
impl=compiler/kernel/boolean.rs.wvl
build() {
    "$wvl" compile SourceRows.main stdlib/compiler/bytes.rs.wvl \
        compiler/parser/*.rs.wvl compiler/kernel/{term,reduce,infer,replay,affine}.rs.wvl \
        "$1" tests/verify/rows.rs.wvl -o "$tmp/$2.cjs"
}
build "$impl" clean
sed 's/let implication = branch(guard, post, yes());/let implication = yes();/' \
    "$impl" > "$tmp/weakened.rs.wvl"
grep -Fq 'let implication = yes();' "$tmp/weakened.rs.wvl"
build "$tmp/weakened.rs.wvl" weakened
cd "$tmp"
cat > gate.rs.wvl <<'WVL'
module Gate
export pick
fn pick(a:Bool,b:Bool,c:Bool,d:Bool)->Bool
    requires {a && b && !c && d}
    proves {result == (a && d)}
{
    let skip=c || !b;
    if skip {false} else {true}
}
WVL
sed 's/if skip {false} else {true}/if skip {false} else {false}/' gate.rs.wvl >bad.rs.wvl
sed 's/a \&\& b \&\& !c \&\& d/a \&\& !a/' gate.rs.wvl >empty.rs.wvl
sed 's/,d:Bool//;s/ \&\& d//g' gate.rs.wvl >three.rs.wvl
for sample in gate three; do
    test "$(node clean.cjs < "$sample.rs.wvl")" = 42
    "$wvl" verify --entry Gate.pick "$sample.rs.wvl" | grep 'kernel-checked'
done
for sample in bad empty; do
    test "$(node clean.cjs < "$sample.rs.wvl")" = 1
    if "$wvl" verify --entry Gate.pick "$sample.rs.wvl" >out 2>&1; then
        echo "Accepted $sample"; exit 1
    fi
done
test "$(node weakened.cjs <gate.rs.wvl)" = 42
test "$(node weakened.cjs <bad.rs.wvl)" = 2
for d in rs py ml logo law lisp ex; do
    "$wvl" convert gate.rs.wvl --to "$d" -o "$d"
    "$wvl" verify --entry Gate.pick "$d/gate.$d.wvl" | grep 'kernel-checked'
done
echo 'Boolean refinements replayed. Independent row audit rejected a weakened translation.'
