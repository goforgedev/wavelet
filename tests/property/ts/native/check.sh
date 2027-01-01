#!/usr/bin/env bash
set -euo pipefail
compiler=$(command -v "$1")
case "$compiler" in /*) ;; *) compiler="$PWD/$compiler";; esac
d=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp "$d/../../java/native/identity.lawspec" "$d/identity.ts" "$work"
cp "$d/../../threshold.lawspec" "$work"
cd "$work"
unset WVL_COUNT WVL_CASE WVL_REPLAY WVL_SEED WVL_LAW
export WVL_REFERENCE="$work/disabled"
"$compiler" spec hegel identity.lawspec --target ts --bindings identity.ts \
    --seed 42 --count 64 -o suite
test -s suite/laws.json
test -s suite/model.ts
test ! -e suite/model.mjs
test ! -e suite/check.mjs
cmp identity.ts suite/identity.ts
cd suite
grep -q 'impl.copy(' model.ts
grep -q 'impl.echo(' model.ts
if grep -q 'hegelLink' model.ts; then exit 1; fi
npm install --ignore-scripts --no-audit --no-fund
npm test >passed
test "$(grep -c '^Hegel passed lawCase' passed)" = 4
if command -v tsc >/dev/null; then
    tsc --noEmit --target es2024 --module nodenext --allowImportingTsExtensions \
        --strict --skipLibCheck model.ts
fi
expect() {
    local status=0
    WVL_LAW=lawCase1 node test.mjs >output 2>&1 || status=$?
    if [[ "$status" != "$1" ]] || ! grep -Fq "$2" output; then
        cat output >&2
        exit 1
    fi
}
# Only the binding changes. Confirm a larger draw, shrinking and exact replay.
sed 's/bigint { return value }/bigint { console.log("draw",value); return value >= 7n ? 0n : value }/' \
    ../identity.ts >identity.ts
expect 1 'const draw_1 = 7n'
awk '$1=="draw" && $2+0>7 {larger=1} END {exit !larger}' output
blob=$(sed -n 's/.*reproduceFailure("\([^"]*\)").*/\1/p' output)
test -n "$blob"
WVL_REPLAY="$blob" WVL_SEED=91 expect 1 'const draw_1 = 7n'
test "$(grep '^draw ' output)" = 'draw 7n'
sed 's/bigint { return value }/bigint { return 7 as any }/' ../identity.ts >identity.ts
expect 3 'invalid bigint result from copy'
sed 's/bigint { return value }/bigint { throw Error("intentional") }/' ../identity.ts >identity.ts
expect 3 'intentional'
if grep -q 'failed law' output; then exit 1; fi
cd ..
"$compiler" spec hegel threshold.lawspec --target ts -o standalone
test -s standalone/model.ts
if "$compiler" spec hegel identity.lawspec --target ts -o bad >logs 2>&1; then
    echo 'Unexpectedly accepted missing TypeScript binding' >&2
    exit 1
fi
test ! -e bad
grep -E 'bindings' logs
echo 'Direct TypeScript properties, shrinking, blob replay and failures passed'
