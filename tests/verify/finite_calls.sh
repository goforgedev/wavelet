#!/usr/bin/env bash
# Check local calls at ordinary build time independently of kernel replay.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_STDLIB=$PWD/stdlib WVL_REFERENCE="$work/no-reference"
cd "$work"
gate() {
    printf 'module Gate\nexport pick\n%s\n%s\n' "$1" "$2" >gate.rs.wvl
}
reject() {
    local expected=$1
    shift
    if "$wvl" check "$@" gate.rs.wvl >log 2>&1; then
        echo "unexpected acceptance, wanted $expected" >&2
        cat gate.rs.wvl >&2
        exit 1
    fi
    grep -Fq "$expected" log || { cat gate.rs.wvl log >&2; exit 1; }
}
combine='fn combine(x:Bool,y:Bool)->Bool {let rev=!y; x && rev}'
claim='fn pick(a:Bool,b:Bool)->Bool proves {result==(a && !b)}'
call="$claim {combine(a,b)}"
gate "$combine" "$call"
"$wvl" check gate.rs.wvl
"$wvl" web Gate gate.rs.wvl -o gate.mjs
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import {pick} from './gate.mjs'
for (const a of [false,true]) for (const b of [false,true]) {
  assert.equal(pick(a,b),a && !b)
}
JS

gate "$combine" 'fn pick(a:Bool,b:Bool)->Bool proves {result==combine(a,b)} {a && !b}'
"$wvl" check gate.rs.wvl
gate "$combine" 'fn pick(a:Bool,b:Bool)->Bool requires {combine(a,b)}
    proves {result} {combine(a,b)}'
"$wvl" check gate.rs.wvl
gate "$combine" "$claim {let out=combine(a,b); out}"
"$wvl" check gate.rs.wvl
# Each argument must still see the caller, even if an earlier argument has
# already assigned a formal of that name in the helper.
gate 'fn f(y:Bool,x:Bool)->Bool {let rev=!x; y && rev}' \
    'fn pick(x:Bool,y:Bool)->Bool proves {result==(x && !y)} {let rev=f(x,y); rev}'
"$wvl" check gate.rs.wvl
gate 'fn f(x:Bool)->Bool {!x}
fn g(x:Bool,y:Bool,z:Bool,t:Bool)->Bool {if x {y} else {z && t}}' \
    'fn pick(x:Bool,y:Bool)->Bool proves {result==(x && !y)} {g(x,f(y),y,false)}'
"$wvl" check gate.rs.wvl

gate 'fn combine(x:Bool,y:Bool)->Bool {let rev=!y; x || rev}' "$call"
reject 'proof failed for a=false, b=false'
gate "$combine" "$claim {combine(b,a)}"
reject 'proof failed for a=false, b=true'
gate "$combine" 'fn pick(a:Bool,b:Bool)->Bool requires {combine(a,a)}
    proves {result} {combine(a,b)}'
reject 'proof requires a nonempty domain'
gate 'fn combine(x:Bool,x:Bool)->Bool {x}' "$call"
reject 'shadowed'

unsupported='unsupported proof fragment'
gate 'fn combine(x:Bool,y:Bool)->Bool needs {State} {x && !y}' \
    'fn pick(a:Bool,b:Bool)->Bool needs {State} proves {true} {combine(a,b)}'
reject "$unsupported"
for clause in 'requires {x}' 'proves {result==(x && !y)}' 'ensures {result==(x && !y)}'; do
    gate "fn combine(x:Bool,y:Bool)->Bool $clause {x && !y}" "$call"
    reject "$unsupported"
done
recursive='fn combine(x:Bool,y:Bool)->Bool {false && combine(y,x)}'
gate "$recursive" "$call"
reject "$unsupported"
gate "$recursive" 'fn pick(a:Bool,b:Bool)->Bool proves {!result} {false && combine(a,b)}'
reject "$unsupported"
gate 'fn inv(y:Bool)->Bool {!y}
fn combine(x:Bool,y:Bool)->Bool {x && inv(y)}' "$call"
"$wvl" check gate.rs.wvl

# A shared leaf can occur in both arms and be called twice in the same
# argument. Reversing one inner edge changes a reachable truth table row.
chain='fn combine(x:Bool,y:Bool)->Bool {let z=neg(neg(x)); both(z,neg(y))}
fn both(x:Bool,y:Bool)->Bool {neg(either(neg(x),neg(y)))}
fn either(x:Bool,y:Bool)->Bool {x || y}
fn neg(a:Bool)->Bool {!a}'
gate "$chain" "$call"
"$wvl" check gate.rs.wvl
gate "${chain/both(z,neg(y))/both(y,neg(z))}" "$call"
reject 'proof failed for a=false, b=true'

# Reject a cycle even when short circuiting hides it at runtime.
gate 'fn combine(x:Bool,y:Bool)->Bool {x && neg(y)}
fn neg(z:Bool)->Bool {if true {!z} else {combine(z,z)}}' "$call"
reject "$unsupported"
gate 'fn combine(x:Bool,y:Bool)->Bool {x && neg(y)}
fn neg(z:Bool)->Bool requires {z} {!z}' "$call"
reject "$unsupported"

# Four edges fit. A fifth edge exceeds the active path bound. Branching
# repeated calls have an additional limit even at a depth of four.
layers='fn flip(x:Bool)->Bool {!x}
fn one(x:Bool)->Bool {flip(x)}
fn two(x:Bool)->Bool {one(x)}
fn three(x:Bool)->Bool {two(x)}'
gate "$layers" 'fn pick(x:Bool)->Bool proves {result!=x} {three(x)}'
"$wvl" check gate.rs.wvl
gate "$layers
fn four(x:Bool)->Bool {three(x)}" 'fn pick(x:Bool)->Bool proves {result!=x} {four(x)}'
reject "$unsupported"
gate 'fn r(x:Bool)->Bool {x}
fn s(x:Bool)->Bool {r(x) && r(x) && r(x) && r(x) && r(x)}
fn t(x:Bool)->Bool {s(x) && s(x) && s(x) && s(x) && s(x)}
fn u(x:Bool)->Bool {t(x) && t(x) && t(x) && t(x) && t(x)}' \
    'fn pick(x:Bool)->Bool proves {result==x} {u(x)}'
reject "$unsupported"
gate 'fn f(a:Bool,b:Bool,c:Bool,d:Bool,e:Bool)->Bool {a}' \
    'fn pick(x:Bool)->Bool proves {result==x} {f(x,x,x,x,x)}'
reject "$unsupported"
gate 'fn combine(x:Bool,y:Bool)->Bool {let extra=1; x && !y}' "$call"
reject "$unsupported"
long=$(printf ' && true%.0s' {1..65})
gate "fn combine(x:Bool,y:Bool)->Bool {x && !y$long}" "$call"
reject "$unsupported"
gate 'fn f()->Bool {false}' 'fn pick(x:Bool)->Bool proves {!result} {f()}'
reject "$unsupported"
printf 'module Provider\nexport combine\n%s\n' "$combine" >provider.rs.wvl
printf 'module Gate\nimport Provider (combine)\nexport pick\n%s\n' "$call" >gate.rs.wvl
reject "$unsupported" provider.rs.wvl
echo 'Local Boolean calls passed nine finite proofs, four runtime rows and twenty refusals.'
