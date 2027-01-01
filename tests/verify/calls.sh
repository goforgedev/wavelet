#!/usr/bin/env bash
# Compare finite checking, dependent proof replay and independent source rows.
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
sed 's/term(arg(call, i), s)/term(arg(call, count(call) - 1 - i), s)/' \
    "$impl" > "$tmp/swapped.rs.wvl"
grep -Fq 'count(call) - 1 - i' "$tmp/swapped.rs.wvl"
build "$tmp/swapped.rs.wvl" swapped
cp tests/verify/calls.rs.wvl "$tmp/"
cd "$tmp"
sed 's/a \&\& b;/b \&\& a;/' calls.rs.wvl > equivalent.rs.wvl
sed 's/a \&\& b;/a || b;/' calls.rs.wvl > changed.rs.wvl
sed 's/choose(deny, a, c, invert(c))/choose(invert(c), c, a, deny)/' \
  calls.rs.wvl > reversed.rs.wvl
sed 's/    !a$/    invert(a)/' calls.rs.wvl > recursive.rs.wvl
sed 's/    !a$/    !c/' calls.rs.wvl > leaked.rs.wvl
sed 's/fn invert(a: Bool) -> Bool/& requires { a }/' calls.rs.wvl > guarded.rs.wvl
sed 's/    !a$/    !b/' calls.rs.wvl > shadow.rs.wvl
sed 's/    !a$/    !a || (a \&\& !a)/' calls.rs.wvl > longer.rs.wvl
for f in calls equivalent longer; do
    test "$(node clean.cjs < "$f.rs.wvl")" = 42
    "$wvl" check "$f.rs.wvl"
    "$wvl" verify --entry Gate.pick "$f.rs.wvl" | grep kernel-checked
done
for f in changed reversed recursive guarded leaked shadow; do
    test "$(node clean.cjs < "$f.rs.wvl")" = 1
    if "$wvl" check "$f.rs.wvl" >log 2>&1; then
        echo "Accepted $f"; exit 1
    fi
    if [[ "$f" == changed || "$f" == reversed ]]; then
        grep -F 'proof failed for' log
    fi
done
# A deliberately wrong argument order proves the broken declaration.
# Independent source evaluation still catches the bad witness.
test "$(node swapped.cjs < reversed.rs.wvl)" = 2
for f in equivalent longer; do
    if "$wvl" verify --entry Gate.pick --against "$f.rs.wvl" calls.rs.wvl >log 2>&1; then
        echo "Replayed changed helper $f"; exit 1
    fi
    grep -F 'replay rejected' log
done
for d in rs py ml logo law lisp ex; do
    "$wvl" convert calls.rs.wvl --to "$d" -o "$d"
    "$wvl" verify --entry Gate.pick --against "$d/calls.$d.wvl" calls.rs.wvl |
        grep kernel-checked
done
echo 'Call-by-value proof replay, private scopes and swapped-argument mutation passed.'
