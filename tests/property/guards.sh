#!/usr/bin/env bash
# Use the pinned dependency installed by check.sh or a private temp prefix.
set -euo pipefail
wvl=$(command -v "${1:?pass the compiler}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
base=$(cd "$(dirname "$0")/../.." && pwd)
work=$(mktemp -d "${2:-${TMPDIR:-/tmp}}/guards.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
cd "$work"
if [[ $# -eq 1 ]]; then
    npm install --ignore-scripts --no-fund --no-audit --prefix "$work" \
        @hegeldev/hegel@0.6.11
fi
export WVL_REFERENCE="$work/none"
unset WVL_LAW WVL_REPLAY WVL_SEED WVL_COUNT WVL_CASE
cp "$base"/tests/lawspec/refined/{ordered,paired,narrow}.lawspec .
sed 's/a < b/not (a = -1 and b = 2)/' paired.lawspec > false.lawspec
sed 's/b > a/b > a and b < a/' paired.lawspec > empty.lawspec
sed 's/s.lo < s.hi/s.lo = s.hi/' ordered.lawspec > nested.lawspec
sed 's/x >= -3 and x <= 3/x > 81105 and x < 81108/' paired.lawspec > far.lawspec
sed 's/a < b/a != 81106/' far.lawspec > farFalse.lawspec
for name in paired ordered narrow far false empty nested farFalse; do
    "$wvl" spec hegel "$name.lawspec" --count 512 --seed 42 -o "$name"
done
for name in paired ordered narrow far; do
    for seed in 42 7331; do
        WVL_SEED=$seed node "$name/test.mjs" >log
        grep -F "Hegel passed lawCase1" log
        if [[ $name == ordered ]]; then
            grep -F "Hegel passed lawCase2" log
        fi
    done
done
# Engine selection is made using the checked shape before any draws.
"$wvl" spec test ordered.lawspec --seed 42 --count 128 >log
grep -F "Hegel passed lawCase2" log
cat >wide.lawspec <<'SPEC'
unit sample.wide

law "|Unbounded integers stay standalone| is
  definition:
    for all (x :: Integer) =>
      x = x
    end for all
  end definition
end law

end unit
SPEC
"$wvl" spec test wide.lawspec --count 12 >log 2>&1
grep -F 'js seed=42 count=12 passed' log
if "$wvl" spec hegel wide.lawspec -o large >log 2>&1; then exit 1; fi
grep -F 'unsupported Hegel domain' log
test ! -e large
# An exact unsigned word has a finite domain. Preserve every bit through
# the generated model, including lists and arithmetic above signed max.
cp "$base/tests/verify/projection.lawspec" .
cp "$base/tests/lawspec/units/"{numbers,bounds}.lawspec .
for unit in projection numbers bounds; do
    "$wvl" spec test "$unit.lawspec" --count 128 --seed 42 >log
    grep -F 'Hegel passed lawCase2' log
    if [[ $unit == projection ]]; then grep -F 'Hegel passed lawCase4' log; fi
done
sed -e 's/:: Integer/:: UInt64/' -e 's/x = x/x < 9223372036854775808/' \
    -e 's/Unbounded integers stay standalone/Upper half is reachable/' \
    wide.lawspec >word.lawspec
"$wvl" spec hegel word.lawspec --seed 42 --count 512 -o word
if node empty/test.mjs >log 2>&1; then exit 1; fi
grep -Eq 'FilterTooMuch|Unsatisfiable' log
replay() {
    local name=$1 key=$2 example=$3
    if node "$name/test.mjs" >fail 2>&1; then exit 1; fi
    grep -F "failed law $key " fail
    grep -F 'const draw_1 =' fail >draw
    grep -F "$example" draw
    local blob
    blob=$(sed -n 's/.*reproduceFailure("\([^"]*\)").*/\1/p' fail)
    test -n "$blob"
    if WVL_LAW=$key WVL_REPLAY="$blob" node "$name/test.mjs" >log 2>&1; then
        exit 1
    fi
    grep -F "failed law $key " log
    grep -F 'const draw_1 =' log >again
    cmp draw again
}
# Offsets are well away from default scalar edge samples. Later
# declarations depend on values chosen earlier in the same draw.
cp "$base/examples/lawspec/views/canonical/window.lawspec" .
sed 's/start <= focus and focus < stop/focus != 81237/' window.lawspec \
    >offset-false.lawspec
sed 's/stop <= 81239/stop <= 81234/' window.lawspec >offset-empty.lawspec
for name in window offset-false offset-empty; do
    "$wvl" spec hegel "$name.lawspec" --count 128 --seed 42 -o "$name"
done
for seed in 42 7331; do
    WVL_SEED=$seed node window/test.mjs >log
    grep -F 'Hegel passed lawCase1' log
done
if node offset-empty/test.mjs >log 2>&1; then exit 1; fi
grep -Eq 'FilterTooMuch|Unsatisfiable' log
for name in offset-false offset-empty; do
    if "$wvl" spec test "$name.lawspec" --engine standalone \
        --count 512 >log 2>&1; then exit 1; fi
    case $name in
        offset-false) grep -F 'failed law Dependent offsets' log ;;
        offset-empty) grep -F 'no eligible inputs' log ;;
    esac
done
"$wvl" spec test window.lawspec --target browser --count 128
replay offset-false lawCase1 '[81234n, 81238n, 81237n]'
# List size is measured after drawing the list, including during shrinking.
cp "$base/examples/lawspec/views/canonical/cuts.lawspec" .
sed 's/prelude.at index items != Absent/index != 1/' cuts.lawspec >missing.lawspec
"$wvl" spec hegel cuts.lawspec --count 128 -o cuts
"$wvl" spec hegel missing.lawspec --count 128 -o missing
node cuts/test.mjs
"$wvl" spec test cuts.lawspec --target browser --count 128
if "$wvl" spec test missing.lawspec --engine standalone --count 128 >log 2>&1
then
    exit 1
fi
grep -F 'failed law Every index' log
replay missing lawCase2 '[[0n, 0n], 1n]'

# Both binder spellings must select the identical plan and replay key.
for unit in window cuts; do
    sed 's/::/of type/g' "$unit.lawspec" >"$unit-long.lawspec"
    "$wvl" spec hegel "$unit-long.lawspec" --count 128 -o "$unit-long"
    cmp "$unit/laws.json" "$unit-long/laws.json"
    "$wvl" spec test "$unit-long.lawspec" --engine standalone --count 128
done

# An explicit choice for the first field leaves the later guards live.
cat >starts.lawspec <<'LAW'
harness page.boundaries for sample.page is
  strategy starts :: Int32 is
    one of 81235, 81236, 81237
  end strategy
  for law "|Dependent offsets stay inside the delivered page|
    use starts for start
  end for law
end harness
LAW
"$wvl" spec hegel window-long.lawspec --harness starts.lawspec \
    --count 128 -o mixed
node - <<'JS'
const assert = require('node:assert/strict')
const [first, ...rest] = require('./mixed/laws.json').laws[0].types
assert.equal(first, 'Int32:one:81235:81236:81237')
assert.deepEqual(rest, require('./window/laws.json').laws[0].types.slice(1))
JS
node mixed/test.mjs

# Finite enum ordinals are constructed by the checked Wavelet model.
# Only Brass makes the changed witness impossible. Require exact replay.
cp "$base"/examples/lawspec/views/canonical/choice.lawspec .
cp "$base"/tests/property/choices.lawspec .
cp "$base"/examples/lawspec/views/canonical/quantifiers.lawspec .
cp "$base"/examples/lawspec/views/canonical/indicator.lawspec .
for file in choice choices quantifiers indicator; do
    "$wvl" spec test "$file.lawspec" --count 128 --seed 7331 >log
    grep -F 'Hegel passed lawCase2' log
done
sed 's/alternate != Brass/alternate = Brass/' choice.lawspec > wrong.lawspec
"$wvl" spec hegel wrong.lawspec --seed 42 --count 128 -o finishes
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import * as m from './finishes/model.mjs'
assert.equal(m.lawCount_Finish(), 3n)
for (const i of [0n,1n,2n])
    assert.deepEqual(m.lawChoice_Finish(i), [Number(i)])
for (const i of [-1n,3n])
    assert.throws(() => m.lawChoice_Finish(i), /requires failed/)
JS
replay finishes lawCase1 '[2]'
replay word lawCase1 '[0, false, "9223372036854775808"]'
replay false lawCase1 '[-1n, 2n]'
replay farFalse lawCase1 '[81106n, 81107n]'
replay nested lawCase2 '[[0,'
echo "Hegel guarded pairs and nested data passed with replay"
