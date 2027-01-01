#!/usr/bin/env bash
set -euo pipefail
base=$(cd "$(dirname "$0")" && pwd)
compiler=$(command -v "$1")
case "$compiler" in /*) ;; *) compiler="$PWD/$compiler";; esac
shift
if (( $# == 0 )); then
    set -- js ts go beam jvm clr wasm arm64-macos x86_64-linux
fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled"
"$compiler" format --check "$base"

# Negative fixtures share the same imported helpers as the successful trace.
# Keep all output paths private, including any source auto-formatting.
fixture() {
    local id=$1
    cat > "$work/$id.rs.wvl" <<END
module Reject
import Transfer (
    Ticket, Amount, reserve, handoff, redeem, ticket, pass, identify
)
export main
$2
END
}
body() {
    fixture "$1" "fn main() -> Int needs { State } { $2 }"
}
body duplicate 'let x=reserve(21); redeem(x)+redeem(x)'
body moved 'let x=reserve(21); let y=x; redeem(y)+redeem(x)'
body abandoned 'let unused=handoff(reserve(42),false); 42'
body lostTicket 'let unused=pass(ticket(),1); 42'
body twice 'let x=ticket(); if identify(x)==identify(x) {42} else {0}'
body branch 'let x=reserve(1); if true {redeem(x)} else {0}'
body short 'let x=ticket(); if false && identify(x)==fresh_resource() {42} else {0}'
body consumeRaw 'consume(42)'
body compareOwners 'if ticket()==ticket() {42} else {0}'
body useAmount 'reserve(40)+2'
body wrongType 'redeem(ticket())'
body rawToken 'let x=fresh_resource(); if identify(x)==x {42} else {0}'
fixture dropped 'fn skip(unused:Ticket)->Int{42}
fn main()->Int needs {State} {skip(ticket())}'
fixture sameCall 'fn pair(a:Amount,b:Amount)->Int{redeem(a)+redeem(b)}
fn main()->Int{let owner=reserve(21);pair(owner,owner)}'
fixture missingEffect 'fn main()->Int {
    let t=ticket(); if identify(t)==fresh_resource(){42}else{0}
}'
fixture field 'struct Box { amount: Amount } fn main()->Int {42}'
fixture nested 'type Wrapped = linear Amount
fn main()->Int {42}'
fixture output 'fn main()->Amount {reserve(42)}'
fixture tokenOutput 'fn main()->Ticket needs {State} {ticket()}'
fixture input 'fn main(x:Amount)->Int { redeem(x) }'
fixture tokenInput 'fn main(x:Ticket)->Int {let id=identify(x);42}'

# Borrowed scalars may be read or forwarded, never captured or returned.
body consumeBorrow 'consume(borrow(42))'
body readRaw 'read(42)'
body borrowOwner 'read(borrow(reserve(42)))'
body borrowTicket 'let r=borrow(ticket());42'
fixture borrowInput 'type Ref=borrow Int
fn main(r:Ref)->Int{read(r)}'
fixture keyInput 'type Ref=borrow ResourceId
fn main(r:Ref)->Int{42}'
fixture escape 'type Ref=borrow Int
fn escape(r:Ref)->Ref{r}
fn main()->Int{read(escape(borrow(42)))}'
fixture keyEscape 'type Ref=borrow ResourceId
fn escape(r:Ref)->Ref{r}
fn main()->Int{42}'
fixture capture 'type Ref=borrow Int
type Reader=fn(Int)->Int
fn add(r:Ref,n:Int)->Int{read(r)+n}
fn stash(r:Ref)->Reader{add(r)}
fn main()->Int{42}'
fixture borrowField 'type Ref=borrow Int
struct Box{r:Ref}
fn main()->Int{42}'
fixture borrowCollection 'type Ref=borrow ResourceId
type Refs=Vec<Ref>
fn main()->Int{42}'
fixture rawView 'type Ref=borrow Int
fn inspect(r:Ref)->Int{read(r)}
fn main()->Int{inspect(42)}'
fixture viewMismatch 'type Ref=borrow Int
fn inspect(r:Ref)->Int{read(r)}
fn main()->Int needs {State}{inspect(borrow(fresh_resource()))}'

# Nominal and ownership checks must precede representation changes.
fixture ownerUse 'struct Stamp{value:Int}
type Owned=linear Stamp
fn main()->Int{let r=linear(Stamp(21));Stamp_value(consume(r))+Stamp_value(consume(r))}'
fixture ownerLoss 'struct Stamp{value:Int}
fn main()->Int{let r=linear(Stamp(42));42}'
fixture nominal 'struct A{v:Int}
struct B{v:Int}
fn main()->Int{A_v(B(42))}'
fixture fieldAccess 'struct A{v:Int}
fn main()->Int{A_v(linear(A(42)))}'
fixture keyRaw 'struct A{v:ResourceId}
fn main()->Int{let key=A(42);42}'
fixture recordOutput 'struct A{v:Int}
fn main()->A{A(42)}'
fixture linearRecord 'struct A{v:Int}
type Owned=linear A
fn main()->Owned{linear(A(42))}'
fixture updateRaw 'struct A{v:Int}
struct B{member:A}
fn main()->Int{A_v(B_member(with_B_member(B(A(0)),42)))}'
fixture updateIdentity 'struct A{v:ResourceId}
fn main()->Int needs {State}{let x=with_A_v(A(fresh_resource()),42);42}'
fixture updateMoved 'struct A{v:Int}
struct B{member:A}
fn main()->Int{let p=linear(B(A(2)));let v=with_B_member(consume(p),A(42));A_v(B_member(consume(p)))}'
fixture updateDropped 'struct A{v:Int}
struct B{member:A}
fn main()->Int{let p=linear(B(A(2)));let v=linear(with_B_member(consume(p),A(42)));42}'
fixture nestedStruct 'struct A{v:Int, other:Int}
struct B{a:A}
fn nested(r:B)->Int{A_v(B_a(r))}
fn main()->Int{nested(B(A(42,1)))}'
fixture cyclic 'struct A{other:B}
struct B{other:A}
fn unused(a:A)->Int{42}
fn main()->Int{42}'
fixture updateMismatch 'struct A{v:Int}
struct B{v:Int}
struct C{a:A}
fn main()->Int{A_v(C_a(with_C_a(C(A(2)),B(42))))}'
fixture updateEntry 'struct A{v:Int}
struct B{a:A}
fn main()->B{with_B_a(B(A(1)),A(42))}'
fixture variant 'enum V{Just(value:Int)}
fn get(v:V)->Int{42}
fn main()->Int{get(Just(42))}'
fixture ownerEscape 'struct A{v:Int}
type View=borrow A
fn leak(v:View)->View{v}
fn main()->Int{42}'

# Nested product inputs are supported with their original nominal types.
fixture productTwice 'struct Pair{key:Int,other:Int}
fn main()->Int{let p=linear(Pair(1,2));Pair_key(consume(p))+Pair_other(consume(p))}'
fixture productMissing 'struct Pair{key:Int,other:Int}
fn main()->Int{let p=linear(Pair(1,2));42}'
fixture productMismatch 'struct Pair{key:Int,other:Int}
struct Imitation{key:Int,other:Int}
fn readKey(p:Pair)->Int{Pair_key(p)}
fn main()->Int{readKey(Imitation(42,1))}'
fixture productIdentity 'struct Pair{key:ResourceId,other:Int}
fn main()->Int{let p=Pair(42,1);42}'
fixture productEntry 'struct Pair{key:Int,other:Int}
fn main()->Pair{Pair(42,1)}'
fixture productReturn 'struct Pair{key:Int,other:Int}
fn main()->Int{let pair=build(Pair(41,1));Pair_key(pair)+Pair_other(pair)}
fn build(p:Pair)->Pair{let value=relay(p);value}
fn relay(p:Pair)->Pair{p}'
fixture guardedResult 'struct Pair{key:Int,other:Int}
fn build(n:Int)->Pair requires {n>0} {Pair(n,1)}
fn main()->Int{let p=build(42);Pair_key(p)}'
fixture resultTwice 'struct Pair{key:Int,other:Int}
type Owner=linear Pair
fn make()->Owner{linear(Pair(21,21))}
fn main()->Int{let p=make(); Pair_key(consume(p))+Pair_other(consume(p))}'
fixture resultDiscard 'struct Pair{key:Int,other:Int}
type Owner=linear Pair
fn make()->Owner{linear(Pair(21,21))}
fn main()->Int{let p=make(); 42}'
fixture resultEffect 'struct Pair{key:Int,id:ResourceId}
fn make()->Pair needs {State}{Pair(42,fresh_resource())}
fn main()->Int{let p=make(); Pair_key(p)}'
fixture dynamicProduct 'struct Pair{key:Int,other:Int}
fn choose(t:Bool,p:Pair)->Pair{if t {p}else{Pair(1,2)}}
fn main()->Int{let p=choose(true,Pair(42,1)); Pair_key(p)}'
fixture identityMap 'struct LivePair {stamp:Int, id:ResourceId}
type Tokens=Map<Int,LivePair>
fn main()->Int needs {State}{
    let xs=Tokens_empty();
    let map=Tokens_put(xs,1,LivePair(42,fresh_resource()));
    let pair=Tokens_get(map,1);
    LivePair_stamp(pair)
}'
fixture otherMap 'type Table=Map<Int,Bool>
fn main()->Int{
    let xs=Table_empty();
    let map=Table_put(xs,1,true);
    let ok=Table_get(map,1);
    if ok {42} else {0}
}'
fixture unprotectedArm 'type Table=Map<Int,Int>
fn main()->Int{
    let xs=Table_empty();
    if Table_has(xs,1){42}else{Table_get(xs,1)}
}'
fixture unrelatedGuard 'type Table=Map<Int,Int>
fn main()->Int{
    let root=Table_empty();
    let xs=Table_put(root,1,42);
    let yes=Table_has(xs,1) && Table_get(root,1)==42;
    if yes {42}else{0}
}'
fixture changedLookupKey 'type Table=Map<Int,Int>
fn main()->Int{
    let xs=Table_empty();
    let map=Table_put(xs,1,42);
    if Table_has(map,1){Table_get(map,2)}else{0}
}'
fixture evaluatedLookupKey 'type Table=Map<Int,Int>
fn key()->Int needs {Console}{let x=print(3);1}
fn main()->Int needs {Console}{
    let xs=Table_empty();
    let map=Table_put(xs,1,42);
    if Table_has(map,key()){Table_get(map,key())}else{0}
}'
fixture productVariant 'struct Pair{key:Int,other:Char}
fn get(p:Pair)->Int{Pair_key(p)}
fn main()->Int{get(Pair(42,char_of(65)))}'
fixture borrowed 'struct Pair{key:Int, other:Int}
type Ref=borrow Pair
fn get(r:Ref)->Int {Pair_key(read(r))}
fn main()->Int {get(borrow(Pair(42,1)))}'
fixture once 'type Once=once fn(Int)->Int
fn use(f:Once)->Int { invoke(f,42) }
fn main()->Int {42}'
fixture record 'struct Pair {key:Int, other:Int}
type Owner=linear Pair
fn take(p:Owner)->Int {Pair_key(consume(p))}
fn main()->Int {take(linear(Pair(42,1)))}'

# Exercise the actual definitions without importing the unrelated
# queue, data structures or multi-field pool state into a scalar build.
pool="$base/../../../stdlib/resources/pool.rs.wvl"
{
    echo 'module PoolScope'
    echo 'import PoolProtocol (sameIdentity)'
    echo 'export Scope, sameScope, Key, Proof, samePool, Access, Work, unlockTask'
    sed -n '/^enum Scope$/,/^}$/p; /^fn sameScope(/,/^}$/p;
        /^struct Key$/,/^}$/p; /^struct Proof$/,/^}$/p; /^fn samePool(/,/^}$/p;
        /^enum Access$/,/^}$/p; /^type Work =/p; /^fn unlockTask(/,/^}$/p' "$pool"
} > "$work/actual.rs.wvl"
{
    echo 'module PoolScope'
    echo 'export Stamps'
    sed -n '/^type Stamps = Map</,+1p' "$pool"
} > "$work/stamps.rs.wvl"

# The test boundary exposes reveal to exercise direct partial application.
{
   echo 'module PoolScope'
   echo 'import PoolProtocol (sameIdentity)'
   echo 'export Scope, sameScope, Key, Proof, samePool, Access, Lease, reveal, issue, slotOf, generation, blank, Task, Work, unlockTask, Claim, Claims, Stamps, Report, Dispatch, Requests, Queue, State, Token, Owner, unlock, seal'
   sed -n '/^enum Scope$/,/^}$/p; /^fn sameScope(/,/^}$/p;
       /^struct Key$/,/^}$/p; /^struct Proof$/,/^}$/p; /^fn samePool(/,/^}$/p;
       /^enum Access$/,/^}$/p; /^type Lease =/p; /^fn reveal(/,/^}$/p;
       /^fn issue(/,/^}$/p; /^fn generation(/,/^}$/p;
       /^fn slotOf(/,/^}$/p; /^fn blank(/,/^}$/p;
       /^type Task =/p; /^type Work =/p; /^fn unlockTask(/,/^}$/p;
       /^type Token = /p; /^type Owner = /p;
       /^fn unlock(/,/^}$/p; /^fn seal(/,/^}$/p;
       /^struct State$/,/^}$/p; /^struct Queue$/,/^}$/p; /^struct Report$/,/^}$/p; /^struct Dispatch$/,/^}$/p;
       /^type Requests = /p; /^struct Claim$/,/^}$/p; /^type Claims = Map</,+1p;
       /^type Stamps = Map</,+1p' "$pool"
} > "$work/lease-api.rs.wvl"

flow_reject() {
    local change=$1 pattern=$2
    sed "$change" "$base/taskflow.rs.wvl" >"$work/moved-task.rs.wvl"
    if "$compiler" build --target "$target" --entry TaskFlow.main \
        "${lease[@]}" "$work/moved-task.rs.wvl" -o "$work/bad" \
        >"$work/log" 2>&1; then
        echo "$target accepted invalid task transfer $change" >&2
        exit 1
    fi
    grep -Fq "$pattern" "$work/log" || { cat "$work/log" >&2; exit 1; }
    test ! -e "$work/bad"
}
lease_case() {
    local name=$1 body=$2
    cat > "$work/$name.rs.wvl" <<WVL
module LeaseControl
import PoolScope (Key, Scope, Lease, Proof, Access, issue, slotOf, generation)
export main
fn change(p:Proof,k:Access)->Proof{
    Proof(Proof_pool(p),Proof_slot(p),Proof_generation(p)+1)
}
fn access()->Access needs {Console}{let seen=print(66);Resume()}
fn unrelated(k:Access)->Proof{Proof(Key(1,Replay()),1,42)}
fn main()->Int needs {Console}{
    let key=Key(1,Replay());
    let p=Proof(key,20,21);
    let t=issue(key,20,22);
    $body
}
WVL
}
lease_case changedLease 'let a=change(p);generation(a)+slotOf(a)'
lease_case computedAccess 'Proof_slot(t(access()))+generation(t)'
lease_case otherFunction 'generation(unrelated)'
lease_case badAccess 'Proof_slot(t(1))+generation(t)'
lease_reject() {
    local name=$1 pattern=$2
    if "$compiler" build --target "$target" --entry LeaseControl.main \
        "${lease[@]}" "$work/$name.rs.wvl" -o "$work/bad" >"$work/log" 2>&1; then
        echo "$target accepted unsupported receipt $name" >&2
        exit 1
    fi
    grep -Fq "$pattern" "$work/log" || { cat "$work/log" >&2; exit 1; }
    test ! -e "$work/bad"
}

enumScope='enum Scope{Replay, Live(token:ResourceId)}'
fixture forged "$enumScope
fn main()->Int{let s=Live(42);42}"
fixture naked "$enumScope
fn plain(k:ResourceId)->Int{42}
fn main()->Int{plain(Replay())}"
fixture missingReplay "$enumScope
fn test(s:Scope)->Int{cases(s,Live(_),42)}
fn main()->Int{test(Replay())}"
fixture repeatedLive "$enumScope
fn test(s:Scope)->Int{cases(s,Live(_),42,Live(_),0,Replay(),0)}
fn main()->Int{test(Replay())}"
fixture leaks "$enumScope
fn test(s:Scope,k:ResourceId)->Bool{cases(s,Live(token),true,Replay(),k==token)}
fn main()->Int{42}"
fixture reuseScope "$enumScope
fn main()->Int{let s=linear(Replay());let a=consume(s);let b=consume(s);42}"
fixture scopeEntry "$enumScope
fn main()->Scope{Replay()}"
fixture optionalOptional "$enumScope
enum Maybe{Missing,Present(s:Scope)}
fn probe(x:Maybe)->Int {42}
fn main()->Int{probe(Present(Replay()))}"
fixture wrongPayload 'enum Maybe{Missing,Present(value:Int)}
fn probe(x:Maybe)->Int {42}
fn main()->Int{probe(Present(1))}'
fixture unsupportedCase "$enumScope
fn probe(x:Scope)->Int{cases(x,Live(_),1,_,2)}
fn main()->Int{probe(Replay())}"
fixture computedBinder "$enumScope
fn probe(x:Scope)->Scope{x}
fn main()->Int needs {State}{
    let k=fresh_resource();
    cases(probe(Live(k)),Live(id),if id==k{42}else{0},Replay(),0)
}"

fixture lazyBinder "$enumScope
fn probe(x:Scope)->Scope{x}
fn main()->Int needs {State}{
    let k=fresh_resource();
    if true {42} else {cases(probe(Live(k)),Live(id),if id==k{42}else{0},Replay(),0)}
}"

reject() {
    local id=$1 expected=$2
    if "$compiler" build --target "$target" --entry Reject.main \
        "$base/transfer.rs.wvl" "$work/$id.rs.wvl" -o "$work/bad" >"$work/log" 2>&1; then
        echo "$target accepted $id" >&2
        exit 1
    fi
    grep -Fq "$expected" "$work/log" || { cat "$work/log" >&2; exit 1; }
    test ! -e "$work/bad"
}
stamp_trap() {
    local entry=$1.$2 kind
    shift 2
    if "$compiler" run --target "$target" --entry "$entry" "$@" \
        >"$work/out" 2>"$work/err"; then
        echo "$target did not trap in $entry" >&2
        exit 1
    fi
    local pattern="$trapPattern|badarith|DivideByZero"
    case "$entry" in
        StampTrace.keyFault|GuardedStamps.trap|ClaimTrace.fieldFault) kind=arithmetic ;;
        *) kind=missing ;;
    esac
    case "$target.$kind" in
        js.missing) pattern='missing key' ;;
        wasm.missing) pattern=unreachable ;;
        arm64-macos.missing|x86_64-linux.missing) pattern='Wavelet trap 1' ;;
        arm64-macos.arithmetic|x86_64-linux.arithmetic) pattern='Wavelet trap 3' ;;
    esac
    if grep -Fxq 66 "$work/out" "$work/err" || ! grep -Eiq "$pattern" \
        "$work/out" "$work/err"; then
        cat "$work/out" "$work/err" >&2
        exit 1
    fi
}
task_reject() {
    local change=$1 expected=$2
    sed "$change" "$base/tasks.rs.wvl" >"$work/task.rs.wvl"
    if "$compiler" build --target "$target" --entry TaskTrace.main \
        "${products[0]}" "${products[1]}" "$work/task.rs.wvl" \
        -o "$work/bad" >"$work/log" 2>&1; then
        echo "$target accepted task mutation $change" >&2
        exit 1
    fi
    grep -Fq "$expected" "$work/log" || { cat "$work/log"; exit 1; }
    test ! -e "$work/bad"
}
source "$base/requests.sh"
source "$base/status.sh"
source "$base/dispatch.sh"
source "$base/localqueue.sh"
source "$base/state.sh"
source "$base/owner.sh"
source "$base/open.sh"
source "$base/note.sh"
source "$base/write.sh"
source "$base/mode.sh"
source "$base/drain.sh"
source "$base/stop.sh"
source "$base/validate.sh"
source "$base/deferred.sh"
source "$base/arms.sh"
source "$base/decisions.sh"
source "$base/probe.sh"
source "$base/observe.sh"
source "$base/nested-observer.sh"
source "$base/terminal.sh"
source "$base/manual-api.sh"
source "$base/pending.sh"
source "$base/event.sh"
source "$base/assign.sh"
source "$base/scan.sh"
source "$base/queue-report.sh"
source "$base/listener.sh"
source "$base/admission.sh"
source "$base/filter.sh"
source "$base/cancel.sh"
source "$base/handoff.sh"
source "$base/closequeue.sh"
source "$base/retire.sh"
source "$base/give.sh"
source "$base/claimview.sh"
source "$base/watch.sh"
source "$base/deadline.sh"
source "$base/resolve.sh"
source "$base/completion.sh"
source "$base/worker.sh"
source "$base/public-worker.sh"
source "$base/public-handoff.sh"
source "$base/reference-worker.sh"
source "$base/observer-boundary.sh"
source "$base/proved-choices.sh"
source "$base/real-pool.sh"
source "$base/real-queue.sh"
source "$base/real-tasks.sh"
source "$base/real-exhaust.sh"
source "$base/real-owners.sh"
source "$base/real-delivery.sh"
source "$base/queued-pair.sh"
for target do
    request_probes
    status_probes
    dispatch_probes
    queue_probes
    state_probes
    owner_probes
    open_probes
    lookup_probes
    note_probes
    write_probes
    mode_probes
    drain_probes
    stop_probes
    validate_probes
    deferred_probes
    arm_probes
    decision_probes
    probe_probes
    observe_probes
    nested_probes
    terminal_probes
    manual_probes
    pending_probes
    event_probes
    assign_probes
    scan_probes
    report_probes
    listen_probes
    admit_probes
    filter_probes
    cancel_probes
    pass_probes
    closing_probes
    retire_probes
    give_probes
    view_probes
    watch_probes
    deadline_probes
    return_probes
    completion_probes
    worker_probes
    public_worker_probes
    handoff_worker_probes
    reference_worker_probes
    observer_boundary_probes
    choice_probes
    smoke_probes
    queue_consumer_probes
    task_consumer_probes
    expiry_probes
    pair_probes
    delivery_probes
    argument_probes
    assumption_probes
    queued_pair_probes
    answer=$("$compiler" run --target "$target" --entry Intake.main \
        "$base/../../verify/bounds.rs.wvl")
    test "$answer" = 42
    echo "$target proved contract passed"
    answer=$("$compiler" run --target "$target" --entry WindowTrace.main \
        "$base/../../../stdlib/resources/receipts.rs.wvl" \
        "$base/../restart/trace.rs.wvl")
    test "$answer" = 42
    echo "$target receipt window boundaries passed"
    answer=$("$compiler" run --target "$target" --entry OutboxTrace.main \
        "$base/../../../stdlib/resources/"{receipts,outbox}.rs.wvl \
        "$base/../outbox/trace.rs.wvl")
    test "$answer" = 42
    echo "$target outbox decisions passed"
    answer=$("$compiler" run --target "$target" --entry MoveTrace.main \
        "$base/transfer.rs.wvl" "$base/main.rs.wvl")
    if [[ "$answer" != 42 ]]; then
        echo "$target transfer returned $answer" >&2
        exit 1
    fi
    answer=$("$compiler" run --target "$target" --entry BorrowTrace.main \
        "$base/../../../stdlib/resources/pool_protocol.rs.wvl" \
        "$base/transfer.rs.wvl" "$base/receipt.rs.wvl" "$base/borrow.rs.wvl")
    if [[ "$answer" != 42 ]]; then
        echo "$target borrow returned $answer" >&2
        exit 1
    fi
    answer=$("$compiler" run --target "$target" --entry RecordTrace.main \
        "$base/wrappers.rs.wvl" "$base/records.rs.wvl")
    if [[ "$answer" != 42 ]]; then
        echo "$target record transfer returned $answer" >&2
        exit 1
    fi
    trace=("$base/wrappers.rs.wvl" "$base/updates.rs.wvl")
    printf '11\n22\n33\n42\n42\n' >"$work/expected"
    "$compiler" run --target "$target" --entry UpdateTrace.main \
        "${trace[@]}" >"$work/out"
    diff -u "$work/expected" "$work/out"
    # The receiver must run first, even though only the replacement is kept.
    if "$compiler" run --target "$target" --entry UpdateTrace.receiverFault \
        "${trace[@]}" >"$work/out" 2>"$work/err"; then
        echo "$target discarded the failing receiver" >&2
        exit 1
    fi
    trapPattern='Wavelet[ _]trap|division by zero|divide by zero|/ by zero'
    if grep -Fxq 66 "$work/out" "$work/err" || ! grep -Eiq \
        "$trapPattern|badarith|DivideByZero" "$work/out" "$work/err"; then
        cat "$work/out" "$work/err" >&2
        exit 1
    fi
    "$compiler" run --target "$target" --entry ScopeTrace.main \
        "$base/../../../stdlib/resources/pool_protocol.rs.wvl" \
        "$work/actual.rs.wvl" "$base/scope.rs.wvl" >"$work/out"
    printf '17\n18\n19\n42\n' >"$work/expected"
    diff -u "$work/expected" "$work/out"
    products=("$base/../../../stdlib/resources/pool_protocol.rs.wvl"
        "$work/actual.rs.wvl" "$base/products.rs.wvl")
    "$compiler" run --target "$target" --entry ProductTrace.main \
        "${products[@]}" >"$work/out"
    printf '11\n20\n22\n42\n' >"$work/expected"
    diff -u "$work/expected" "$work/out"
    if "$compiler" run --target "$target" --entry ProductTrace.fail \
        "${products[@]}" >"$work/out" 2>"$work/err"; then
        echo "$target discarded the faulting field" >&2
        exit 1
    fi
    if grep -Fxq 66 "$work/out" "$work/err" || ! grep -Eiq \
        "$trapPattern|badarith|DivideByZero" "$work/out" "$work/err"; then
        cat "$work/out" "$work/err" >&2
        exit 1
    fi
    "$compiler" run --target "$target" --entry ProductResult.main \
        "${products[0]}" "${products[1]}" "$base/makers.rs.wvl" \
        "$base/returns.rs.wvl" >"$work/out"
    printf '11\n11\n21\n23\n20\n22\n42\n' >"$work/expected"
    diff -u "$work/expected" "$work/out"
    "$compiler" run --target "$target" --entry TaskTrace.main \
        "${products[0]}" "${products[1]}" "$base/tasks.rs.wvl" >"$work/out"
    printf '20\n33\n44\n45\n42\n' >"$work/expected"
    diff -u "$work/expected" "$work/out"
    task_reject 's/let receipt =/let twice=invoke(task,Resume());let receipt =/' \
        'duplicate linear use'
    task_reject 's/invoke(task, Resume())/p/' 'unconsumed linear values'
    task_reject 's/invoke(task, Resume())/if true {invoke(task,Resume())} else {p}/' \
        'branches consume different linear values'
    task_reject 's/invoke(task, Resume())/invoke(task, 0)/' 'expected PoolScope.Access'
    task_reject 's/bind(unlockTask, linear(p))/bind(unlockTask, p)/' 'expected'
    fields=("${products[0]}" "${products[1]}" "$base/nested.rs.wvl")
    "$compiler" run --target "$target" --entry ProductFields.main \
        "${fields[@]}" >"$work/out"
    printf '1\n2\n3\n4\n5\n6\n7\n8\n9\n10\n42\n' >"$work/expected"
    diff -u "$work/expected" "$work/out"
    for fault in discardedFault overwriteFault; do
        if "$compiler" run --target "$target" --entry "ProductFields.$fault" \
            "${fields[@]}" >"$work/out" 2>"$work/err"; then
            echo "$target failed to evaluate the receiver in $fault" >&2
            exit 1
        fi
        if grep -Fxq 66 "$work/out" "$work/err" || ! grep -Eiq \
            "$trapPattern|badarith|DivideByZero" "$work/out" "$work/err"; then
            cat "$work/out" "$work/err" >&2
            exit 1
        fi
    done
    choices=("${products[0]}" "${products[1]}" "$base/choice.rs.wvl")
    "$compiler" run --target "$target" --entry ProductChoice.main \
        "${choices[@]}" >"$work/out"
    printf '10\n10\n20\n22\n30\n40\n42\n' >"$work/expected"
    diff -u "$work/expected" "$work/out"
    if "$compiler" run --target "$target" --entry ProductChoice.fail \
        "${choices[@]}" >"$work/out" 2>"$work/err"; then
        echo "$target discarded the selected fault" >&2
        exit 1
    fi
    if grep -Fxq 66 "$work/out" "$work/err" || ! grep -Eiq \
        "$trapPattern|badarith|DivideByZero" "$work/out" "$work/err"; then
        cat "$work/out" "$work/err" >&2
        exit 1
    fi
    lease=("$base/../../../stdlib/resources/pool_protocol.rs.wvl"
        "$work/lease-api.rs.wvl")
    "$compiler" run --target "$target" --entry LeaseTrace.main \
        "${lease[@]}" "$base/lease.rs.wvl" >"$work/out"
    printf '1\n20\n22\n30\n42\n' >"$work/expected"
    diff -u "$work/expected" "$work/out"
    lease_reject badAccess 'expected PoolScope.Access'
    for id in changedLease otherFunction computedAccess; do
        if [[ $target == js ]]; then
            "$compiler" run --target js --entry LeaseControl.main \
                "${lease[@]}" "$work/$id.rs.wvl" >"$work/out"
            if [[ $id == computedAccess ]]; then
                printf '66\n42\n' >"$work/expected"
            else
                printf '42\n' >"$work/expected"
            fi
            diff -u "$work/expected" "$work/out"
        else
            lease_reject "$id" unsupported
        fi
    done
    "$compiler" run --target "$target" --entry TaskFlow.main \
        "${lease[@]}" "$base/taskflow.rs.wvl" >"$work/out"
    printf '20\n22\n30\n42\n' >"$work/expected"
    diff -u "$work/expected" "$work/out"
    flow_reject 's/let next =/let twice=relay(task);let next =/' \
        'duplicate linear use'
    flow_reject 's/let task =/let lost=claim(t);let task =/' \
        'unconsumed linear values'
    flow_reject '/^    else/,$ s/^        next$/        claim(t)/' \
        'branches consume different linear values'
    flow_reject 's/invoke(t, Resume())/invoke(t, 0)/' 'expected PoolScope.Access'
    changed='s/bind(unlockTask, linear(proof))/bind(shifted,linear(proof))/'
    if [[ $target == js ]]; then
        sed "$changed" "$base/taskflow.rs.wvl" >"$work/changed.rs.wvl"
        "$compiler" run --target js --entry TaskFlow.main \
            "${lease[@]}" "$work/changed.rs.wvl" >"$work/out"
        printf '20\n22\n30\n43\n' >"$work/expected"
        diff -u "$work/expected" "$work/out"
    else
        flow_reject "$changed" unsupported
    fi
    claims=("${lease[@]}" "$base/claims.rs.wvl")
    "$compiler" run --target "$target" --entry ClaimTrace.main \
        "${claims[@]}" >"$work/out"
    printf '2\n7\n41\n11\n30\n2\n42\n' >"$work/expected"
    diff -u "$work/expected" "$work/out"
    answer=$("$compiler" run --target "$target" --entry ClaimTrace.mixed \
        "${claims[@]}")
    test "$answer" = 42
    answer=$("$compiler" run --target "$target" --entry ClaimTrace.bySlot \
        "${claims[@]}")
    test "$answer" = 42
    stamp_trap ClaimTrace missing "${claims[@]}"
    stamp_trap ClaimTrace fieldFault "${claims[@]}"
    maps=("$work/stamps.rs.wvl" "$base/stamps.rs.wvl")
    "$compiler" run --target "$target" --entry StampTrace.main \
        "${maps[@]}" >"$work/out"
    printf '3\n20\n4\n33\n3\n22\n30\n3\n3\n42\n' >"$work/expected"
    diff -u "$work/expected" "$work/out"
    stamp_trap StampTrace absent "${maps[@]}"
    stamp_trap StampTrace emptyRead "${maps[@]}"
    stamp_trap StampTrace divergent "${maps[@]}"
    stamp_trap StampTrace keyFault "${maps[@]}"
    lookup=("$work/stamps.rs.wvl" "$base/lookup.rs.wvl")
    "$compiler" run --target "$target" --entry GuardedStamps.main \
        "${lookup[@]}" >"$work/out"
    printf '20\n42\n' >"$work/expected"
    diff -u "$work/expected" "$work/out"
    for id in sizeTrace retained; do
        answer=$("$compiler" run --target "$target" \
            --entry "GuardedStamps.$id" "${lookup[@]}")
        test "$answer" = 42
    done
    stamp_trap GuardedStamps trap "${lookup[@]}"
    stamp_trap GuardedStamps missingPair "${lookup[@]}"
    stamp_trap GuardedStamps removed "${lookup[@]}"
    reject resultEffect 'undeclared effects'
    for id in borrowed record nestedStruct productReturn computedBinder dynamicProduct; do
        answer=$("$compiler" run --target "$target" --entry Reject.main \
            "$base/transfer.rs.wvl" "$work/$id.rs.wvl")
        test "$answer" = 42
    done
    reject productMismatch 'expected Reject.Pair'
    reject productIdentity 'expected ResourceId'
    reject forged 'expected ResourceId'
    reject naked 'expected ResourceId'
    reject missingReplay 'non-exhaustive case analysis'
    reject repeatedLive 'unreachable arm'
    reject leaks 'unknown value'
    reject reuseScope 'duplicate linear use'
    reject scopeEntry 'expected an exported nullary entry'
    for id in duplicate moved twice sameCall ownerUse updateMoved productTwice resultTwice; do
        reject "$id" 'duplicate linear use'
    done
    for id in abandoned lostTicket dropped ownerLoss updateDropped productMissing resultDiscard; do
        reject "$id" 'unconsumed linear values'
    done
    reject branch 'branches consume different linear values'
    reject short 'short circuit consumes linear value'
    reject consumeRaw 'invalid consume'
    reject compareOwners 'unsupported equality'
    reject useAmount 'expected Int'
    reject wrongType ': expected'
    reject rawToken ': expected'
    reject missingEffect 'undeclared effects'
    reject field 'borrowed, mutable or linear field'
    reject nested 'invalid or cyclic type alias'
    reject consumeBorrow 'invalid consume'
    reject readRaw 'invalid read'
    reject borrowOwner 'invalid capability'
    reject borrowTicket 'invalid capability'
    reject escape 'invalid or cyclic signature escape'
    reject keyEscape 'invalid or cyclic signature escape'
    reject capture 'escaping borrow or mutable capture'
    reject borrowField 'invalid or cyclic signature Box_r'
    reject borrowCollection 'invalid collection element'
    reject rawView ': expected'
    reject viewMismatch ': expected'
    reject updateRaw 'expected Reject.A'
    reject updateMismatch 'expected Reject.A'
    reject updateIdentity 'expected ResourceId'
    reject nominal 'expected Reject.A'
    reject fieldAccess 'expected Reject.A'
    reject keyRaw 'expected ResourceId'
    reject ownerEscape 'invalid or cyclic signature leak'
    for id in output tokenOutput input tokenInput borrowInput keyInput \
        recordOutput linearRecord updateEntry productEntry; do
        reject "$id" 'expected an exported nullary entry'
    done
    if [[ "$target" != js ]]; then
        for id in identityMap otherMap changedLookupKey evaluatedLookupKey \
            unprotectedArm unrelatedGuard; do
            reject "$id" 'unsupported'
        done
        reject optionalOptional 'unsupported signature'
        reject wrongPayload 'unsupported signature'
        reject unsupportedCase 'unsupported operation switch'
        reject lazyBinder 'unsupported operation switch'
        for id in once productVariant guardedResult cyclic variant; do
            reject "$id" 'unsupported signature'
        done
    fi
    echo "$target linear transfer, scalar views, records, scopes and rejection checks passed"
done
