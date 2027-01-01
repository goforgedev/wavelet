#!/usr/bin/env bash
set -euo pipefail
compiler=$(command -v "$1")
case "$compiler" in /*) ;; *) compiler="$PWD/$compiler";; esac
d=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp "$d/../../java/native/identity.lawspec" "$d"/{text.mjs,identity.js} "$work"
cd "$work"
unset WVL_COUNT WVL_CASE WVL_REPLAY WVL_SEED WVL_LAW
export WVL_REFERENCE="$work/disabled"
suite() {
    "$compiler" spec hegel identity.lawspec --target js --bindings "$1" \
        --bindings text.mjs --seed 42 --count 64 -o "$2"
    cmp "$1" "$2/$1"
    cmp text.mjs "$2/text.mjs"
    test ! -e "$2/model.ts"
    test ! -e "$2/check.mjs"
    node --check "$2/model.mjs"
    grep -q 'impl.copy(' "$2/model.mjs"
}
suite identity.js suite
cp identity.js alternate.mjs
suite alternate.mjs alternate
cp suite/package.json .
npm install --ignore-scripts --no-audit --no-fund
for module in suite alternate; do
    node "$module/test.mjs" >passed
    test "$(grep -c '^Hegel passed lawCase' passed)" = 4
done
expect() {
    local status=0
    WVL_LAW=lawCase1 node suite/test.mjs >output 2>&1 || status=$?
    if [[ "$status" != "$1" ]] || ! grep -Fq "$2" output; then
        cat output >&2
        exit 1
    fi
}
sed 's/{ return value }/{ console.log("draw",value); return value>=7n ? 0n : value }/' \
    identity.js >suite/identity.js
expect 1 'const draw_1 = 7n'
awk '$1=="draw" && $2+0>7 {larger=1} END {exit !larger}' output
blob=$(sed -n 's/.*reproduceFailure("\([^"]*\)").*/\1/p' output)
test -n "$blob"
WVL_REPLAY="$blob" WVL_SEED=87 expect 1 'const draw_1 = 7n'
test "$(grep '^draw ' output)" = 'draw 7n'
sed 's/{ return value }/{ return 7 }/' identity.js >suite/identity.js
expect 3 'invalid bigint result from copy'
if grep -q 'failed law' output; then exit 1; fi
echo 'Direct JavaScript ESM bindings, replay and result checks passed'
