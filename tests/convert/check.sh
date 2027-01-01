#!/usr/bin/env bash
set -euo pipefail
base=$(cd "$(dirname "$0")/../.." && pwd)
wvl=${1:-wvl}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled"
mkdir -p "$work/sample/nested" "$work/sample/node_modules" "$work/sample/target"
cp "$base"/examples/armboot/*.wvl "$work/sample/nested/"
cd "$work/sample"
printf 'def !!!\n' > node_modules/bad.py.wvl
cp node_modules/bad.py.wvl target/
ln -s node_modules/bad.py.wvl linked.py.wvl
printf 'module Textual\nexport say\n// retain a note\nfn say() -> Text { "π 🌊" }\n' > text.rs.wvl
for view in rs py ml logo ex lisp law canonical java; do
    "$wvl" convert --to "$view" --check
    test ! -e "wavelet-$view"
    "$wvl" convert --to "$view"
    test "$(find "wavelet-$view" -type f | wc -l)" -eq 7
    test "$("$wvl" run "wavelet-$view/nested")" = 42
    suffix=.$view
    if test "$view" = canonical; then suffix=; fi
    grep -q 'retain a note' "wavelet-$view/text${suffix}.wvl"
    "$wvl" convert "wavelet-$view" --to rs -o "$work/reverse-$view"
    test "$("$wvl" run "$work/reverse-$view/nested")" = 42
    test "$("$wvl" run --entry Textual.say "$work/reverse-$view/text.rs.wvl")" = 'π 🌊'
    if "$wvl" convert --to "$view" 2>/dev/null; then exit 1; fi
done
cp nested/one.py.wvl nested/six.py.wvl
if "$wvl" convert --to py -o failed 2>"$work/log"; then exit 1; fi
grep -qi collision "$work/log"
test ! -e failed
printf 'fn broken(' > late.rs.wvl
if "$wvl" convert --from rs --to ml -o failed 2>"$work/log"; then exit 1; fi
grep -q 'late.rs.wvl' "$work/log"
test ! -e failed
test -f text.rs.wvl

# Bare Logo procedures still see sibling declarations with a selection filter.
"$wvl" convert nested --from logo --to rs -o "$work/logo-only"
test "$(find "$work/logo-only" -type f | wc -l)" -eq 1
grep -q 'bump(x)' "$work/logo-only/two.rs.wvl"
"$wvl" convert nested/two.logo.wvl --to rs -o "$work/one"
cmp "$work/one/two.rs.wvl" "$work/logo-only/two.rs.wvl"

# Extended views include law, flow, generics and Option matching. Keep
# same-stem examples apart to exercise all 81 source/destination pairs.
for view in rs py ml logo ex lisp law canonical java; do
    mkdir -p "$work/extended/$view"
    if test "$view" = canonical; then
        cp "$base/tests/views/all.wvl" "$work/extended/$view/"
    elif test "$view" = law || test "$view" = java; then
        cp "$base/tests/views/all.$view.wvl" "$work/extended/$view/"
    else
        cp "$base/examples/parity/all.$view.wvl" "$work/extended/$view/"
    fi
done
cp -R "$base/examples/parity/mixed" "$base/examples/structures" \
    "$base/examples/grants" "$work/extended/"
for view in rs py ml logo ex lisp law canonical java; do
    "$wvl" convert "$work/extended" --to "$view" -o "$work/full-$view"
    "$wvl" convert "$work/full-$view" --to rs -o "$work/returned-$view"
    diff -qr "$work/full-rs" "$work/returned-$view"
done

# Preserve a UTF-8 BOM and CRLF. Product is also a Logo arithmetic operator.
printf '\357\273\277module Factor\r\nexport main\r\nfn product(x: Int) -> Int { x + 2 }\r\nfn main() -> Int { product(40) }\r\n' > factor.rs.wvl
"$wvl" convert factor.rs.wvl --to logo -o "$work/factor"
"$wvl" convert "$work/factor" --to rs -o "$work/restored"
for entry in "$work/factor/factor.logo.wvl" "$work/restored/factor.rs.wvl"; do
    test "$(head -c3 "$entry")" = "$(printf '\357\273\277')"
    awk '/[^\r]$/ { exit 1 }' "$entry"
done

# An imported binary minus shadows unary Logo minus. A call to make with
# a string argument must also stay distinct from Logo's binding syntax.
mkdir -p "$work/shadow"
cat >"$work/shadow/paint.rs.wvl" <<'WVL'
module Paint
import Arithmetic (minus, make)
export main
fn main() -> Int { minus(make("42"), 1) }
WVL
"$wvl" convert "$work/shadow" --to logo -o "$work/paint"
"$wvl" convert "$work/paint" --to rs -o "$work/painted"
grep -Fq 'minus(make("42"), 1)' "$work/painted/paint.rs.wvl"

node "$base/tests/convert/comments.mjs" "$wvl" "$work/comments"
node "$base/tests/convert/matrix.mjs" "$wvl"
node "$base/tests/convert/selection.mjs" "$wvl" "$work/selection"
