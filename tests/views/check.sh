#!/usr/bin/env bash
set -euo pipefail
base=$(cd "$(dirname "$0")/../.." && pwd)
wvl=${1:-wvl}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled"
mkdir "$work/mixed"
cp "$base"/examples/armboot/*.wvl "$work/mixed/"
sed 's/fn main(/fn prior(/' "$base/examples/armboot/six.rs.wvl" > "$work/mixed/six.rs.wvl"
cp "$base/tests/views/seven.law.wvl" "$work/mixed/"
test "$("$wvl" run "$work/mixed"/*.wvl)" = 42
"$wvl" format --check "$work/mixed"
"$wvl" convert "$work/mixed" --from law --to rs -o "$work/law-only"
test "$(find "$work/law-only" -type f | wc -l)" -eq 1
grep -q 'let x = answer(20);' "$work/law-only/seven.rs.wvl"
grep -q 'Enter a program' "$work/law-only/seven.rs.wvl"
for view in rs py ml ex logo lisp law canonical java; do
    "$wvl" convert "$work/mixed" --to "$view" -o "$work/$view"
    test "$("$wvl" run "$work/$view"/*.wvl)" = 42
    "$wvl" convert "$work/$view" --to law -o "$work/law-$view"
    test "$("$wvl" run "$work/law-$view"/*.wvl)" = 42
done
cat > "$work/block.law.wvl" <<'WVL'
function choose(x of type Int,yes of type Bool)->Int is
definition:
if yes then
x
else
0
end if
end definition
end function
function main()->Int is choose(42,true) end function
WVL
"$wvl" format "$work/block.law.wvl"
"$wvl" format --check "$work/block.law.wvl"
grep -q '^      x$' "$work/block.law.wvl"
test "$("$wvl" run "$work/block.law.wvl")" = 42
printf '%s\n' 'if 20 + 22 = 42 then 42 else 0 end if' > "$work/script.law.wvl"
"$wvl" convert "$work/script.law.wvl" --to rs -o "$work/expr"
"$wvl" convert "$work/expr" --to law -o "$work/reverse"
grep -q 'end if' "$work/reverse/script.law.wvl"
printf '%s\n' '-- A comment carrying UTF-8 before a long line: π 🌊 here is some additional text that wraps beyond eighty columns.' \
    'function main() -> Int is if 100 - 58 = 42 and (10 + 10 + 22) = 42 then 42 else 0 end if end function' > "$work/long.law.wvl"
"$wvl" format "$work/long.law.wvl"
"$wvl" format --check "$work/long.law.wvl"
LC_ALL=C awk 'length > 80 { exit 1 }' "$work/long.law.wvl"
test "$("$wvl" run "$work/long.law.wvl")" = 42
"$wvl" convert "$work/long.law.wvl" --to ml -o "$work/notes"
grep -q 'π 🌊' "$work/notes/long.ml.wvl"
for body in 'let x = 42 in x' 'if true then 42 else 0' 'definition: 42 end law'; do
    printf 'function main() -> Int is %s end function\n' "$body" > "$work/bad.law.wvl"
    if "$wvl" convert "$work/bad.law.wvl" --to rs -o "$work/bad" 2>"$work/error"; then exit 1; fi
    grep -q 'bad.law.wvl' "$work/error"
    test ! -e "$work/bad"
done

bash "$base/tests/views/modules.sh" "$wvl"

bash "$base/tests/views/grouped.sh" "$wvl"
