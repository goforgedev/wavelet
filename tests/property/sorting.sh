#!/usr/bin/env bash
# Run under tests/property/check.sh inside a local Hegel installation.
set -euo pipefail
wvl=$1
root=$(cd "$(dirname "$0")/../.." && pwd)
export WVL_REFERENCE=$PWD/absent WVL_STDLIB=$root/stdlib
unset WVL_CASE WVL_LAW WVL_REPLAY WVL_SEED WVL_COUNT
mkdir sorting
cd sorting
cp "$root/examples/lawspec/sort.rs.wvl" .
cp "$root/examples/lawspec/views/canonical/sorting/"* .
spec() {
    if [[ -n $LSBIN ]]; then "$LSBIN" "$@"; else "$wvl" spec "$@"; fi
}
LSBIN=${LAWSPEC:-}
reject() {
    local reason=$1
    shift
    if "$@" > failure.log 2>&1; then echo "unexpected success $*" >&2;exit 1;fi
    grep -Fq "$reason" failure.log || { cat failure.log >&2; exit 1; }
}

# Repetition is intentional. Dropping either occurrence keeps the result
# ordered, so only a multiplicity-sensitive oracle can detect this change.
sed 's/^fn bind_sort(/fn reference(/' sort.rs.wvl > broken.rs.wvl
cat >>broken.rs.wvl <<'WVL'

fn bind_sort(xs: List_Int32) -> List_Int32
{
    if List_Int32_len(xs) == 2
        && List_Int32_get(xs, 0) == List_Int32_get(xs, 1)
    {
        List_Int32_push(List_Int32_empty(), List_Int32_get(xs, 0))
    }
    else
    {
        reference(xs)
    }
}
WVL
for view in canonical py rs ml ex law lisp logo; do
    cp -R "$root/examples/lawspec/views/$view/sorting" "$view"
    suffix=".$view.lawspec"
    if [[ $view == canonical ]];then suffix=.lawspec;fi
    spec fmt --check "$view"
    spec test "$view/order$suffix" --harness "$view/inputs$suffix" \
        --engine standalone --bindings sort.rs.wvl --count 128 > report
    grep -Fq 'count=128 passed' report
done
suite=(order.lawspec --harness inputs.lawspec --count 128)
spec test "${suite[@]}" --engine hegel --bindings sort.rs.wvl >report
grep -q 'Hegel passed lawCase1' report
spec test "${suite[@]}" --target browser --bindings sort.rs.wvl >report
grep -q 'passed' report
reject 'failed law Sorting preserves' spec test "${suite[@]}" \
    --engine standalone --bindings broken.rs.wvl
reject 'Failed law Sorting preserves' spec test "${suite[@]}" \
    --target browser --bindings broken.rs.wvl
spec hegel "${suite[@]}" --bindings broken.rs.wvl -o replay
reject 'Hegel failed lawCase1' node replay/test.mjs
grep -Fq 'const draw_1 = [0n, 0n];' failure.log
blob=$(sed -n 's/.*reproduceFailure("\([^"]*\)").*/\1/p' failure.log)
test -n "$blob"
reject 'failed law lawCase1' env WVL_LAW=lawCase1 WVL_REPLAY="$blob" \
    node replay/test.mjs
echo 'Duplicate removal detected and replayed at [0,0]'

bad() {
    sed "$1" inputs.lawspec > invalid.lawspec
    reject "$2" spec check order.lawspec --harness invalid.lawspec
}
bad 's/bind y/bind x/' 'unique draw name'
bad 's/from edge/from unknown/' 'preceding Int32 strategy'
bad 's/from small/from rows/' 'preceding Int32 strategy'
bad 's/\[x, x\]/[x, unknown]/' 'bound names'
bad 's/\[x, x\]/[x,]/' 'invalid harness or generator header'
bad 's/use rows/use edge/' 'expected a quantified Int32 input'
sed -e 's/for all (xs :: List Int32)/for all (xs :: Int32)/' \
    -e 's/ascending (sort xs) and sameItems xs (sort xs)/xs = xs/' \
    order.lawspec > wrong.lawspec
reject 'expected a quantified List Int32 input' spec check wrong.lawspec \
    --harness inputs.lawspec
sed 's/sameItems xs (sort xs)/sameItems xs true/' order.lawspec > wrong.lawspec
if spec check wrong.lawspec > report 2>&1; then exit 1; fi
echo 'Invalid strategies, repeated bindings and mismatched inputs refused'
