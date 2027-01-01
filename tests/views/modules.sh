#!/usr/bin/env bash
# Named source views enter the structured resolver, including private exports.
set -euo pipefail
wvl=${1:-wvl}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled"
mkdir "$work/original"
cat >"$work/original/app.ml.wvl" <<'WVL'
-- Keep this comment and the mixed import.
module Demo
import Math (twice)
export answer, main
answer : Int
answer = twice 21
main : Int
main = answer ()
WVL
cat >"$work/original/numbers.rs.wvl" <<'WVL'
module Math
export twice
fn hidden(x: Int) -> Int { x + x }
fn twice(x: Int) -> Int { hidden(x) }
WVL
test "$("$wvl" run "$work/original")" = 42
"$wvl" format --check "$work/original"
grep -Fq 'Keep this comment' "$work/original/app.ml.wvl"
for d in ml py rs ex lisp logo law; do
    "$wvl" convert "$work/original" --to "$d" -o "$work/$d"
    test "$("$wvl" run "$work/$d")" = 42
    "$wvl" convert "$work/$d" --to rs -o "$work/back-$d"
    diff -qr "$work/back-ml" "$work/back-$d"
done
test "$("$wvl" run --entry Demo.answer "$work/ml/app.ml.wvl" \
    "$work/law/numbers.law.wvl")" = 42
test "$("$wvl" run --target wasm "$work/lisp/app.lisp.wvl" \
    "$work/ml/numbers.ml.wvl")" = 42
"$wvl" build --target js "$work/ml" -o "$work/ok.cjs"
test "$(node "$work/ok.cjs")" = 42

reject() {
    local needle=$1
    shift
    if "$wvl" build --target js "$@" -o "$work/invalid.cjs" >"$work/log" 2>&1; then
        echo "Unexpectedly accepted $*" >&2
        exit 1
    fi
    grep -Fq "$needle" "$work/log" || { cat "$work/log" >&2; exit 1; }
    test ! -e "$work/invalid.cjs"
}
sed 's/twice/hidden/g' "$work/ml/app.ml.wvl" >"$work/private.ml.wvl"
reject 'private.ml.wvl:' "$work/private.ml.wvl" "$work/ml/numbers.ml.wvl"
reject 'multiple exported main' "$work/ml/app.ml.wvl" "$work/law/app.law.wvl"
printf 'module Broken\nexport main\nmain : Int\nmain = if true then 42\n' >"$work/bad.ml.wvl"
reject 'bad.ml.wvl:' "$work/bad.ml.wvl"
# Import a single named file. Discover the dependency from a different view
# without reading unrelated bodies into the formatter. Preserve exact bytes
# for nonparticipants, including a valid but noncanonical source.
mkdir "$work/siblings"
cp "$work/law/app.law.wvl" "$work/siblings/"
entry=$work/siblings/app.law.wvl
printf 'module Extra\nexport z\nfn z()->Int{0}\n' > "$work/siblings/extra.rs.wvl"
printf 'module Broken\nexport incomplete\ndef incomplete(' > "$work/siblings/broken.py.wvl"
cp "$work/siblings/extra.rs.wvl" "$work/extra"
cp "$work/siblings/broken.py.wvl" "$work/broken"
for form in py rs ml ex logo lisp law; do
    source=$work/siblings/numbers.$form.wvl
    cp "$work/$form/numbers.$form.wvl" "$source"
    test "$("$wvl" run "$entry")" = 42
    test "$("$wvl" run --target wasm "$entry")" = 42
    rm "$source"
done
sed 's/Int) -> Int/Int)->Int/' "$work/py/numbers.py.wvl" > "$work/siblings/numbers.py.wvl"
"$wvl" build --target js "$entry" -o "$work/inferred.cjs"
test "$(node "$work/inferred.cjs")" = 42
cmp "$work/py/numbers.py.wvl" "$work/siblings/numbers.py.wvl"
cmp "$work/extra" "$work/siblings/extra.rs.wvl"
cmp "$work/broken" "$work/siblings/broken.py.wvl"
cp "$work/ml/numbers.ml.wvl" "$work/siblings/"
reject 'ambiguous module Math' "$entry"
test "$("$wvl" run --target wasm "$entry" "$work/siblings/numbers.py.wvl")" = 42
echo 'Named modules passed in seven views.'
