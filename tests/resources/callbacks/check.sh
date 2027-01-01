#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-${WVL:-wvl}}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
base=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled"
cd "$work"
printf x >one
printf yz >two
printf unused >spare
cat >grants.json <<'JSON'
{"version":1,"readers":{"one":"one","two":"two","spare":"spare"}}
JSON
cp "$base/actions.rs.wvl" .
failed=0
probe() {
    local name=$1 expect=$2 action=$3 final=$4 actual
    cat > "$name.rs.wvl" <<WVL
module Probe
grants
import Actions (
    dispatch, relay, run, swap, observe, finish, ban, closeLast, elsewhere,
    examine, sendName, cancel, chain, partial, mapped, tagged,
    peek, revoke, revokeNamed, factory, longer,
    makeCancel, makePrivate, makeClose, makeRevoke, makeRead, makeOpen, measureBy,
    makeChoice, wrapped, primitiveClose, primitiveBan,
    pairFrom, swapFrom, fixedPair, multiOpen, multiClose, multiBan
)
export main
${5:-}
fn main() -> Int needs { Streams }
{
    let a = reader("one");
    let b = reader("one");
    let c = reader("two");
    let done = $action;
    $final
}
WVL
    if "$wvl" build --target js --entry Probe.main "$name.rs.wvl" \
        actions.rs.wvl -o "$name.cjs" >log 2>&1; then
        if [[ $expect != [0-9]* ]]; then
            echo "$name accepted, expected $expect" >&2
        elif actual=$(node "$name.cjs" --grants grants.json) && \
            [[ $actual == "$expect" ]]; then
            return
        else
            echo "$name expected $expect, got $actual" >&2
        fi
    elif [[ $expect != [0-9]* && ! -e $name.cjs ]] && grep -Fq "$expect" log; then
        return
    else
        echo "$name unexpected compiler error" >&2
        cat log >&2
    fi
    ((failed+=1))
}
a='byte_len(read_all_bytes(a))'
b='byte_len(read_all_bytes(b))'
c='byte_len(read_all_bytes(c))'
stale='use of closed or revoked resource'

# A read advances just the chosen cursor. A close ends it. Revocation
# invalidates both cursors for the same authority, preserving the other one.
probe measure 1 'run(a,examine)' "done + $a"
probe observe 0 'dispatch(observe,a)' "$a"
probe close-self "$stale" 'dispatch(finish,a)' "$a"
probe close-other 1 'dispatch(finish,a)' "$b"
probe revoke-self "$stale" 'dispatch(ban,a)' "$a"
probe revoke-other "$stale" 'dispatch(ban,a)' "$b"
probe revoke-independent 2 'dispatch(ban,a)' "$c"
probe primitive-close 1 'dispatch(close_reader,a)' "$b"
probe primitive-revoke "$stale" 'dispatch(revoke_reader,a)' "$b"
probe twice 1 'dispatch(observe,a); let x=dispatch(finish,a)' "$b"

# Propagate aliases, argument permutations and recursive forwarding.
probe forwarded 0 'relay(a,observe)' "$a"
probe forwarded-close "$stale" 'relay(a,finish)' "$a"
probe recursive 1 'chain(finish,a,2)' "$b"
probe recursive-revoke "$stale" 'chain(ban,a,2)' "$b"
probe alias 1 'finish; let x=dispatch(done,a)' "$b"
probe choice 1 'dispatch(if true { finish } else { close_reader },a)' "$b"
probe mixed 'inconsistent resource lifetime' \
    'dispatch(if true { finish } else { observe },a)' "$b"
probe second 2 'swap(a,closeLast,c)' "$c"
probe first "$stale" 'swap(a,closeLast,c)' "$a"

probe transfer 1 'mapped(finish,a)' "$b"
probe transfer-revoked "$stale" 'mapped(ban,a)' "$b"
probe tagged 1 'tagged(a,2,partial)' "$b"
probe tagged-closed "$stale" 'tagged(a,2,partial)' "$a"

# Strictly local rights and literal name parameters also have effects.
probe private-stale "$stale" 'dispatch(elsewhere,a)' "$c"
probe private-independent 1 'dispatch(elsewhere,a)' "$a"
probe literal "$stale" 'sendName("one",cancel)' "$b"
probe named-independent 1 'sendName("two",cancel)' "$a"
probe requires 'reacquisition of revoked grant' \
    'cancel("spare"); let x=dispatch(observe,a)' "$b"

# Known partial applications retain captures and defer effects until called.
probe defer 1 'bind(partial,1)' "$a"
probe partial 1 'dispatch(bind(partial,1),a)' "$b"
probe partial-self "$stale" 'dispatch(bind(partial,1),a)' "$a"
probe implicit 1 'partial(1); let x=done(a)' "$b"
probe implicit-self "$stale" 'partial(1); let x=done(a)' "$a"
probe partial-read 1 'run(a,bind(peek,42))' "done + $a"
probe partial-revoke "$stale" 'dispatch(bind(revoke,1),a)' "$b"
probe partial-revoke-other 2 'dispatch(bind(revoke,1),a)' "$c"
probe partial-name "$stale" 'dispatch(bind(revokeNamed,"two"),a)' "$c"
probe partial-private 1 'dispatch(bind(revokeNamed,"two"),a)' "$a"
probe partial-alias "$stale" '"two"; let x=dispatch(revokeNamed(done),a)' "$c"
probe partial-alias-other 1 '"two"; let x=dispatch(revokeNamed(done),a)' "$a"
probe partial-reacquire 'reacquisition of revoked grant' \
    '"two"; let x=dispatch(bind(revokeNamed,"two"),a); let q=reader(done)' "$b"
probe alias-origin "$stale" \
    '"two"; let q=reader(done); let x=dispatch(bind(revokeNamed,"two"),a)' \
    'byte_len(read_all_bytes(q))'
probe partial-private-requires 'reacquisition of revoked grant' \
    'cancel("two"); let x=dispatch(bind(revokeNamed,"two"),a)' "$b"
probe nested "$stale" 'longer(1); let x=dispatch(bind(done,"two"),a)' "$c"
probe nested-other 1 'longer(1); let x=dispatch(bind(done,"two"),a)' "$a"
probe partial-callback 1 'invoke(bind(dispatch,finish),a)' "$b"
probe partial-callback-self "$stale" 'invoke(bind(dispatch,finish),a)' "$a"
probe partial-callback-ban "$stale" 'invoke(bind(dispatch,ban),a)' "$b"
probe partial-acquire 2 'invoke(bind(factory,"two"),1)' 'byte_len(read_all_bytes(done))'
probe partial-acquire-revoked "$stale" \
    'invoke(bind(factory,"two"),1); let x=revoke_reader(c)' 'byte_len(read_all_bytes(done))'
probe partial-choice 'inconsistent resource lifetime' \
    'dispatch(if true {bind(partial,1)} else {bind(revoke,2)},a)' "$b"

# Factories carry their own module identity and the actual bound scalar.
probe factory-deferred 2 'makeCancel("two")' "$c"
probe factory-close 1 'makeClose(1); let x=done(a)' "$b"
probe factory-close-self "$stale" 'dispatch(makeClose(1),a)' "$a"
probe factory-revoke "$stale" 'dispatch(makeRevoke(1),a)' "$b"
probe factory-revoke-other 2 'dispatch(makeRevoke(1),a)' "$c"
probe factory-read 0 'dispatch(makeRead(),a)' "$a"
probe factory-measure 1 'run(a,measureBy(2))' "done + $a"
probe factory-name "$stale" 'makeCancel("two"); let x=invoke(done,a)' "$c"
probe factory-other 1 'dispatch(makeCancel("two"),a)' "$a"
probe factory-alias "$stale" '"two"; let x=dispatch(makeCancel(done),a)' "$c"
probe factory-private "$stale" 'dispatch(makePrivate(),a)' "$c"
probe factory-private-other 1 'dispatch(makePrivate(),a)' "$a"
probe factory-precondition 'reacquisition of revoked grant' \
    'cancel("two"); let x=dispatch(makePrivate(),a)' "$b"
probe factory-shadow "$stale" 'dispatch(makeCancel("two"),a)' "$c" '
fn actNamed(id:Text, r:Reader) -> Unit needs { Streams } {close_reader(r)}'
probe factory-open 2 'invoke(makeOpen("two"),1)' 'byte_len(read_all_bytes(done))'
probe factory-expired "$stale" 'invoke(makeOpen("two"),1); let x=revoke_reader(c)' \
    'byte_len(read_all_bytes(done))'
probe factory-unknown "$stale" 'dispatch(makeChoice(true),a)' "$b"
probe factory-dynamic 1 'dispatch(makeClose(1+2),a)' "$b"
probe factory-invoke "$stale" 'dispatch(invoke(makeCancel,"two"),a)' "$c"
probe factory-invoke-other 1 'dispatch(invoke(makeCancel,"two"),a)' "$a"
probe factory-wrapper "$stale" 'dispatch(wrapped(0,"two"),a)' "$c"
probe factory-wrapper-other 1 'dispatch(wrapped(0,"two"),a)' "$a"
probe factory-builtin 1 'dispatch(primitiveClose(),a)' "$b"
probe factory-builtin-self "$stale" 'dispatch(primitiveClose(),a)' "$a"
probe factory-builtin-ban "$stale" 'dispatch(primitiveBan(),a)' "$b"
probe factory-distinct 1 \
    'makeCancel("two"); let x=makeCancel("one"); let z=invoke(done,a)' "$b"

# Mutable captures remain forbidden. Unknown closures are conservative.
probe partial-mutable 'escaping borrow or mutable capture' 'bind(closeLast,a)' "$b"
probe partial-dynamic 1 'dispatch(bind(partial,1+2),a)' "$b"
# Multiple captured slots remain distinct after reordering, partial
# application and aliases. A factory call alone has no stream effect.
probe multi-delay 2 'swapFrom("spare","two")' "$c"
probe multi-name "$stale" 'dispatch(pairFrom("two","spare",12),a)' "$c"
probe multi-independent 1 'dispatch(pairFrom("two","spare",12),a)' "$a"
probe multi-alias "$stale" 'swapFrom("spare","two"); let x=invoke(done,a)' "$c"
probe multi-other 1 'dispatch(swapFrom("spare","two"),a)' "$a"
probe multi-precondition 'reacquisition of revoked grant' \
    'cancel("spare"); let x=dispatch(swapFrom("spare","two"),a)' "$c"
probe multi-fixed "$stale" 'dispatch(fixedPair(),a)' "$c"
probe multi-fixed-other 1 'dispatch(fixedPair(),a)' "$a"
probe multi-constant "$stale" 'dispatch(swapFrom("spare",text_concat("t","wo")),a)' "$c"
probe multi-open 2 'invoke(multiOpen("two"),1)' 'byte_len(read_all_bytes(done))'
probe multi-open-expired "$stale" \
    'invoke(multiOpen("two"),1); let x=revoke_reader(c)' 'byte_len(read_all_bytes(done))'
probe multi-close "$stale" 'dispatch(multiClose("two"),a)' "$a"
probe multi-sibling 1 'dispatch(multiClose("two"),a)' "$b"
probe multi-both-left "$stale" 'dispatch(multiBan("two","spare"),a)' "$c"
probe multi-both-right "$stale" 'dispatch(multiBan("spare","two"),a)' "$c"
probe multi-both-other 1 'dispatch(multiBan("spare","two"),a)' "$b"
probe multi-dynamic 1 'dispatch(pairFrom("two","spare",1+2),a)' "$b"

# Equality follows decoded scalar values. Concatenate individual values,
# never the raw spellings of adjacent escape sequences.
probe concat-revoke "$stale" 'cancel(text_concat("o","ne"))' "$b"
probe concat-independent 2 'cancel(text_concat("o","ne"))' "$c"
probe concat-escape "$stale" 'cancel(text_concat("\x74","\u0077o"))' "$c"
probe concat-octal "$stale" 'cancel(text_concat("\157","ne"))' "$a"
probe concat-empty "$stale" 'cancel(text_concat("two",""))' "$c"
probe concat-alias "$stale" 'text_concat("t","w"); let x=cancel(text_concat(done,"o"))' "$c"
probe concat-private "$stale" 'dispatch(bind(revokeNamed,text_concat("t","wo")),a)' "$c"
probe concat-private-other 1 'dispatch(bind(revokeNamed,text_concat("t","wo")),a)' "$a"
probe concat-implicit "$stale" 'dispatch(revokeNamed(text_concat("t","wo")),a)' "$c"
probe concat-factory "$stale" 'dispatch(makeCancel(text_concat("t","wo")),a)' "$c"
probe concat-factory-other 1 'dispatch(makeCancel(text_concat("t","wo")),a)' "$a"
probe concat-open 2 'invoke(makeOpen(text_concat("t","wo")),1)' 'byte_len(read_all_bytes(done))'
probe concat-open-revoked "$stale" \
    'invoke(makeOpen(text_concat("t","wo")),1); let x=revoke_reader(c)' \
    'byte_len(read_all_bytes(done))'
probe concat-arm "$stale" 'cancel(if false {"one"} else {text_concat("tw","o")})' "$c"
probe concat-cases "$stale" 'cancel(cases(Left(),Left(),"two",Right(),text_concat("t","wo")))' "$c" '
enum Flag { Left, Right }'
# A callback with no known implementation remains conservative.
probe unresolved "$stale" '0' '42' '
type Action = fn(Reader) -> Unit needs Streams
fn invalid(f: Action,r: Reader) -> Int needs { Streams } {
    let done=dispatch(f,r);
    byte_len(read_all_bytes(r))
}'
test "$failed" = 0
node "$base/dynamic.mjs" "$wvl"
echo 'Higher-order grant effects passed.'
