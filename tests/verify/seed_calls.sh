#!/usr/bin/env bash
# Exercise the shipped module name, helpers and real dependent modules.
# Add only a private theorem and its two adapters in a temporary copy.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB=$PWD/stdlib WVL_REFERENCE="$tmp/absent"
cp stdlib/seed/bool.rs.wvl "$tmp/"
deps=(stdlib/seed/{testing,integer,text,option,ordering}.rs.wvl stdlib/diagnostics/spans.rs.wvl)
cp "${deps[@]}" "$tmp/"
cd "$tmp"
cat >> bool.rs.wvl <<'WVL'

fn mutual(a:Bool,b:Bool)->Bool {both(implies(a,b),implies(b,a))}
fn exclusive(a:Bool,b:Bool)->Bool {both(either(a,b),!both(a,b))}
fn same(a:Bool,b:Bool)->Bool
    proves {result==(a==b) && !result==exclusive(a,b)}
{mutual(a,b)}
WVL
cat >consumer.rs.wvl <<'WVL'
module Uses
import seed.bool (both,either,implies)
import seed.testing (laws)
import seed.integer (between)
import seed.text (word_start,word_char)
export main
fn check(a:Bool,b:Bool)->Bool {
    both(a,b)==(a && b) && either(a,b)==(a || b) && implies(a,b)==(!a || b)
}
fn main()->Int {
    if check(false,false) && check(false,true) && check(true,false)
        && check(true,true) && laws(12) && laws(-4)
        && between(12,10,13) && !between(9,10,13)
        && word_start(95) && word_char(48) && !word_start(48) && !word_char(45)
    {42} else {0}
}
WVL
deps=({testing,integer,text,option,ordering,spans,consumer}.rs.wvl)
"$wvl" check bool.rs.wvl
"$wvl" verify --entry seed.bool.same bool.rs.wvl | grep -F 'seed.bool.same — kernel-checked'
test "$("$wvl" exec Uses.main bool.rs.wvl "${deps[@]}")" = 42
"$wvl" web Uses bool.rs.wvl "${deps[@]}" -o consumer.mjs
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import {main} from './consumer.mjs'
assert.equal(main(),42n)
JS

reject() {
    local why=$1
    shift
    if "$wvl" "$@" >log 2>&1; then echo "Accepted $*" >&2; exit 1; fi
    grep -Fq "$why" log || { cat log; exit 1; }
}
for key in .seed.bool.same seed..bool.same seed.bool..same seed.bool.same. \
    seed.bool.2same seed.2bool.same 'seed.bad-name.same' same; do
    reject 'wvl verify --entry' verify --entry "$key" bool.rs.wvl
done
for key in seed.other.same seed.bool.none bool.same; do
    reject 'no supported kernel proof' verify --entry "$key" bool.rs.wvl
done

# A changed truth table fails before emitting consumer code. A semantically
# equivalent reorder is provable independently, but cannot reuse a receipt.
sed 's/!a || b/a || b/' bool.rs.wvl > changed.rs.wvl
reject 'proof failed for a=false, b=false' web Uses changed.rs.wvl "${deps[@]}" -o invalid.mjs
test ! -e invalid.mjs
sed 's/!a || b/b || !a/' bool.rs.wvl > equivalent.rs.wvl
"$wvl" verify --entry seed.bool.same equivalent.rs.wvl | grep kernel-checked
reject 'replay rejected' verify --entry seed.bool.same --against equivalent.rs.wvl bool.rs.wvl
for view in rs py ml logo law lisp ex; do
    "$wvl" convert bool.rs.wvl --to "$view" -o "$view"
    "$wvl" verify --entry seed.bool.same --against "$view/bool.$view.wvl" bool.rs.wvl |
        grep kernel-checked
done
echo 'Checked seed.bool through three actual consumers, seven views and eleven entry refusals.'
