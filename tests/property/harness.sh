#!/usr/bin/env bash
# Run inside a clean Hegel installation. No reference or network is needed.
set -euo pipefail
wvl=$1
root=$(cd "$(dirname "$0")/../.." && pwd)
mkdir -p selected
cd selected
cp -R "$root/examples/lawspec/views/canonical/harness" sample
cp "$root/examples/lawspec/bridge.rs.wvl" sample/bindings.rs.wvl
cp "$root/stdlib/pi/link.rs.wvl" .
export WVL_REFERENCE=$PWD/disabled WVL_STDLIB=$root/stdlib
unset WVL_CASE WVL_REPLAY WVL_SEED WVL_COUNT WVL_LAW
spec() {
    if [[ -n ${LAWSPEC:-} ]];then "$LAWSPEC" "$@";else "$wvl" spec "$@";fi
}
reject() {
    local reason=$1
    shift
    if "$@" > failure.log 2>&1; then echo "unexpected success: $*" >&2;exit 1;fi
    grep -Fq "$reason" failure.log || { cat failure.log >&2; exit 1; }
}
files=(--bindings sample/bindings.rs.wvl --bindings link.rs.wvl --count 128)
unit=sample/capacity.lawspec
for view in canonical py rs ml ex logo law lisp java; do
    spec convert sample --to "$view" -o "$view" > convert.log
    suffix=".$view.lawspec"
    if [[ $view == canonical ]]; then suffix=.lawspec;fi
    spec fmt --check "$view"
    spec check "$view/capacity$suffix" --harness "$view/limits$suffix"
    spec test "$view/capacity$suffix" --harness "$view/limits$suffix" \
        --engine standalone "${files[@]}" > result.log
    grep -Fq 'count=128 passed' result.log
    spec test "$view/capacity$suffix" --harness "$view/weighted$suffix" \
        --engine standalone "${files[@]}" > result.log
    grep -Fq 'count=128 passed' result.log
    spec convert "$view" --to canonical -o "back-$view" > convert.log
    for file in capacity limits range weighted; do
        cmp "back-$view/$file.lawspec" "sample/$file.lawspec"
    done
done
echo 'Standalone harness inputs and canonical round trips passed in nine views'

# Expanding the law to include unsupported pool sizes must expose the
# first failing capacity (9). A narrower harness intentionally misses it.
sed 's/slots <= 8/slots <= 12/' "$unit" > expanded.lawspec
sed 's/n <= 8/n <= 12/' sample/range.lawspec > full.lawspec
sed 's/1, 2, 8/1, 2, 9/' sample/limits.lawspec > edge.lawspec
sed 's/one of 8/one of 9/' sample/weighted.lawspec > spike.lawspec
for mode in hegel standalone; do
    for plan in sample/limits.lawspec sample/range.lawspec sample/weighted.lawspec; do
        spec test expanded.lawspec --harness "$plan" --engine "$mode" \
            "${files[@]}" > result.log
        grep -q 'passed' result.log
    done
    reason='failed law An empty bridge'
    if [[ $mode == hegel ]];then reason='Hegel failed lawCase1 An empty bridge';fi
    for plan in full.lawspec edge.lawspec spike.lawspec; do
        reject "$reason" spec test expanded.lawspec --harness "$plan" \
            --engine "$mode" "${files[@]}"
    done
done
reject 'Failed law An empty bridge' spec test expanded.lawspec \
    --harness spike.lawspec --target browser "${files[@]}"
# Inspect slots directly. Shrinkers and random seeds need not sample
# each equally often. The declared ratios must survive normalization.
sed -e 's/n >= 1 and n <= 2/n >= -2 and n <= 0/' \
    -e 's/one of 8/one of 8, 8, 1/' \
    -e 's/frequency 3 usual, 1 spike/frequency 2147483647 usual, 2147483647 spike/' \
    sample/weighted.lawspec > reduced.lawspec
spec hegel "$unit" --harness reduced.lawspec "${files[@]}" -o reduced
grep -Fq '"Int32:one:-2:-1:0:8:8:1"' reduced/laws.json
sed 's/strategy sizes/strategy previous/; /  for law/i\
  strategy sizes :: Int32 is frequency 3 previous, 1 spike end strategy
' sample/weighted.lawspec > nested.lawspec
spec hegel "$unit" --harness nested.lawspec "${files[@]}" -o nested
node - <<'JS'
const assert = require('node:assert/strict');
const slots = require('./nested/laws.json').laws[0].types[0].split(':');
assert.deepEqual(slots.slice(0,2), ['Int32','one']);
assert.equal(slots.length, 34);
for (const [name,count] of [['1',9], ['2',9], ['8',14]])
    assert.equal(slots.filter(value => value === name).length, count);
JS
weight_bad() {
    sed "$1" sample/weighted.lawspec > bad-plan.lawspec
    reject "$2" spec check "$unit" --harness bad-plan.lawspec
    reject "$2" spec convert bad-plan.lawspec --to py -o bad-result
    test ! -e bad-result
}
weight_bad 's/3 usual/2147483648 usual/' 'positive Int32'
weight_bad 's/3 usual/0 usual/' 'positive Int32'
weight_bad 's/3 usual/-1 usual/' 'positive Int32'
weight_bad 's/3 usual/32 usual/' 'more than 32'
weight_bad 's/3 usual/3 unknown/' 'earlier named'
weight_bad 's/3 usual/3 sizes/' 'earlier named'
weight_bad 's/n <= 2/n <= 2147483647/' 'finite Int32'
weight_bad 's/1 spike/1/' 'earlier named'
echo 'Weighted slots reached an outlier on both engines and in Chrome'
spec test py/capacity.py.lawspec --harness py/limits.py.lawspec \
    "${files[@]}" > preferred.log
grep -q 'Hegel passed lawCase1' preferred.log
spec hegel expanded.lawspec --harness full.lawspec "${files[@]}" -o replay
reject 'Hegel failed lawCase1' node replay/test.mjs
grep -q 'const draw_1 = 9n;' failure.log
blob=$(sed -n 's/.*reproduceFailure("\([^"]*\)").*/\1/p' failure.log)
test -n "$blob"
reject 'failed law lawCase1' env WVL_LAW=lawCase1 WVL_REPLAY="$blob" \
    node replay/test.mjs

# The last advertised input must be reachable, including in Chrome.
eight='1, 2, 3, 4, 5, 6, 7, 8'
sed "s/1, 2, 8/$eight, $eight, $eight, 1, 2, 3, 4, 5, 6, 7, 9/" \
    sample/limits.lawspec > last.lawspec
atLimit=(--harness last.lawspec --bindings sample/bindings.rs.wvl
         --bindings link.rs.wvl --count 32)
reject 'failed law An empty bridge' spec test expanded.lawspec \
    --engine standalone "${atLimit[@]}"
reject 'Failed law An empty bridge' spec test expanded.lawspec \
    --target browser "${atLimit[@]}"
sed 's/7, 9/7, 8, 9/' last.lawspec > excessive.lawspec
reject 'one to 32' spec check "$unit" --harness excessive.lawspec
# Guard sampling previously passed this incorrect rule at seed 42.
sed 's/slots <= 8/slots <= 200/' "$unit" > broad.lawspec
reject 'failed law An empty bridge' spec test broad.lawspec --engine standalone \
    --seed 42 "${files[@]}"
# Never narrow a guard to its first conjunction if another branch is valid.
sed 's/slots <= 8/slots <= 8 or slots == 2147483647/' "$unit" > either.lawspec
reject 'failed law An empty bridge' spec test either.lawspec --engine standalone \
    --seed 42 "${files[@]}"
echo 'Hegel counterexample 9 shrank and replayed, both bounded strategies passed'

bad() {
    sed "$1" sample/range.lawspec > invalid.lawspec
    reject "$2" spec check "$unit" --harness invalid.lawspec
}
bad 's/for bridge.capacity/for bridge.other/' 'harness selects another unit'
bad 's/An empty/Another/' 'unknown harness law'
bad 's/for slots/for missing/' 'expected a quantified Int32 input'
bad 's/use sizes/use missing/' 'unknown strategy'
bad 's/use sizes for slots/use sizes for slots use sizes for slots/' 'unique input'
bad 's/n >= 1/n >= 100/' 'ordered inclusive'
bad 's/n <= 8/n <= 2147483648/' 'invalid Int32 bound'
bad 's/n <= 8/n <= -2147483649/' 'invalid Int32 bound'
bad 's/n <= 8/m <= 8/' 'expected n'
bad 's/any/skip/' 'expected any'
reject 'expected any' spec fmt invalid.lawspec
reject 'expected any' spec convert invalid.lawspec --to py -o invalid
test ! -e invalid
reject 'harness requires' spec hegel "$unit" --target go \
    --harness sample/range.lawspec -o skipped
test ! -e skipped
echo 'Wrong harness targets, lost bindings, bad ranges and unsupported policies rejected'
