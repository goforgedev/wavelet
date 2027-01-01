# Resource ownership and runtime-dependent closures

The baseline is Wavelet 7db8fab with the beta.12 npm seed. The comparisons
below use the implementations linked by the [library review](../library.md).
Blood here is [anomalyco/blood][blood]. Rattle is the Rust-style dialect
with the checked [borrow analysis][borrowck] in anthropics/rattle.
These comparisons come from reading the pinned implementations and suites.
Only the Wavelet cases were executed here.

## Capturing a computed value

Closing one reader leaves other cursors on the same named grant open.
Revoking the grant invalidates all its cursors. Computing the count in
`makeClose(text_len(choice()))` used to erase which operation the closure
held. That turned close into a possible revocation. In the other direction,
a computed key stored in a variable could let a revoked reader enter a
helper which wrote a marker before ever reading from that handle.

[TypeState](../../compiler/types/state.rs.wvl) keeps the selected operation
and each ordered scalar slot. A star in the internal summary denotes a
checked Text, Bool or Int that can only be known at runtime. The marker
neither aliases a local name nor causes the expression to run again.
Known positions still carry requirements, revocations and result origins.
A factory with multiple possible targets remains conservative. Capturing
a raw stream, an escaping borrow or an arbitrary aggregate has not become
a way to acquire permission.

In saved JS grant applications, [the emitter](../../compiler/codegen/js.rs.wvl)
checks each grant argument after argument evaluation and before entering
the called body. It checks revocation on the actual authority and tests
stream membership by object identity in the live descriptor registry.
A later argument's effects have already happened. Primitive operations
still enforce lookup, liveness and grant membership. This is a runtime
guard within one trusted host invocation. It supplies no authority to
foreign code and does not establish a static proof of a computed name.

## Implementation and suite comparisons

| Feature | Reference | Wavelet evidence and boundary |
| --- | --- | --- |
| Closure captures | Blood [closure checking][closures] and [held capture tests][held] distinguish safe stored values from returned loans. Rattle checks closures before their makers and passes bounds back in [closures.rt][rt-closures]. [Negative examples][rt-bad] include capturing a local and an insufficiently long borrow. | [Callbacks](../../tests/resources/callbacks/check.sh) preserve resolved operations across wrappers. [Dynamic probes](../../tests/resources/callbacks/dynamic.mjs) vary values in a separate granted file. They distinguish deferred actions, close, revoke, a returned reader and missing authority. General lifetime inference remains open. |
| Exclusive authority | Blood checks [writes and takes on paths][authority], including [two writable captures][once]. Rattle tracks [threats to loans][threats] and checks [moved fields][fields]. | [Aliases](../../tests/resources/aliases/check.sh) rejects duplicate mutable resources, while [identity tests](../../tests/resources/identity/check.sh) check runtime overlap. These checks do not provide arbitrary disjoint field borrowing. |
| Linear services | Blood [join cases][joins] exercise when a loan ends after a task joins. Rattle [pinned captures][pins] exercise the relation between closure moves and pinned data. | [Task tests](../../tests/resources/tasks/) and [exit tests](../../tests/resources/exits/) check explicit handoff and stream cleanup. A consumed linear value is single use. General user-defined destructors on arbitrary exits and suspension are outside this check. |
| File handles | Blood [descriptor operations][fd] include non-owning handles. Its [descriptor suite][fd-tests] covers borrowed reads, reused slots and failed releases. Rattle [file permits][permits] carry claims on descriptors, and [the same-file test][same] compares device and inode before changing a file. | [Contention](../../tests/resources/contention/) uses opened file identity to separate writers and read cursors. Live object membership protects against descriptor reuse. These guards coordinate one JS invocation, not other processes. |
| I/O testing | Blood [MemFs][memfs] owns a simulated tree. Rattle uses [file transfers][transfers] and [reader examples][readers] to exercise standard I/O adapters. | Each dynamic run uses isolated real files. A forbidden side effect must leave the output path absent and the write count zero. There is no general Wavelet switch between simulated and host filesystems here. |

## Nested receipt inputs

[ProductTrace](../../tests/resources/portable/products.rs.wvl) uses the
declarations and comparison functions extracted from the checked-in
[pool](../../stdlib/resources/pool.rs.wvl). The harness runs the same
`Scope`, `Key`, `Proof`, `sameScope` and `samePool` on JS and the eight
scalar targets. A fresh identity with the same integer label has to fail.
A replay key, a changed label and a reused linear receipt have to fail too.
The trace requires three ordered writes, then 42. A separate trap in the
first field must prevent the next argument from printing.

[BuildDriver](../../compiler/driver/driver.rs.wvl) resolves a finite nominal
layout from declared constructors after the type checker has established
the field types. [IRLower](../../compiler/ir/lower.rs.wvl) splits its helper
inputs and local bindings into ordered scalar parameters. Projection on
a checked local selects the exact field range. The compiler still checks
the original ownership and borrow rules first. No public numeric encoding
of a fresh identity is introduced.

Ordinary products accept up to 16 scalar fields per record, including
single-field wrappers and the optional identity encoding. Multi-field
records can hold Int, ResourceId, Bool, Text and verified receipt fields.
Single-field wrappers still require Int or ResourceId. Unsupported enums,
recursive products and product entry signatures stay outside the
scalar ABI. The live queue, indirect task closures, general maps and
directory and network services are still separate work.

## Matching a computed identity

[ScopeTrace](../../tests/resources/portable/scope.rs.wvl) now also binds
a payload from a computed subject. At a complete let or function result,
the compiler stores the expression once before checking the tag. The
Live arm sees this same identity. Replay has no payload. The trace
requires `17 18 19 42`, in order, for the original wildcard case and
the two new named matches. The suite retains a negative case nested
inside a lazy branch because that position cannot safely use the same
temporary outside the branch.

## Reading and updating computed products

At a complete let or result expression a generated field getter may
read a computed record. [ProductFields](../../tests/resources/portable/nested.rs.wvl)
selects a nested key label, replaces an entire Key and updates individual
slot, generation and label fields. It checks old and new values separately.
Its ten prints must arrive once in field order before the final 42.
One deliberate fault occurs in a discarded field. Another occurs in a
field that would be overwritten. Both must trap before printing 66.

The compiler stores all receiver fields in their source order, then the
replacement if present. Only then does it select or replace a range of
those stored values. Nested reads from a local need no temporary.
Updates in arbitrary lazy positions still need a separate let binding.

## Returning a checked product

A helper returning a product can initialize a complete `let`. The compiler
checks its body first, then expands its checked instructions at the binding.
Each argument is evaluated once, in source order, before any helper work.
Private calls keep their original module and locals have separate names at
each call. Its final ordered fields become ordinary typed local bindings.
A synthetic zero body is used only to validate the internal block partition.
That body never enters the runnable program.

[ProductResult](../../tests/resources/portable/returns.rs.wvl) calls
[imported helpers](../../tests/resources/portable/makers.rs.wvl) for a
fresh Key, concrete Proof, linear wrapping and consuming the receipt.
The expected output is `11 11 21 23 20 22 42`, one value per line.
The two identities must differ even when both printed labels match.
The portable suite also covers forward references, duplicated or abandoned
linear results, missing State permission, and refusal to drop a precondition.

A producer can use at most 4096 instructions including the validation
root. A top-level conditional product at a let or producer result binds
its predicate once. Every scalar field then selects its own branch lazily,
in field order. [ProductChoice](../../tests/resources/portable/choice.rs.wvl)
returns a previous receipt on a generation mismatch, chooses a fresh
receipt after a match and transfers a linear owner through a conditional.
It must print `10 10 20 22 30 40 42`. A separate entry must trap before
printing 66. Producers with contracts, arbitrary nested product choices
and unbound nested producer calls stay outside this expansion rule.

## One-use local task

[TaskTrace](../../tests/resources/portable/tasks.rs.wvl) includes the actual
`Access`, `Work` and `unlockTask` definitions from the pool in its build.
A direct `bind(unlockTask, linear(p))` transfers a product to the task.
The captured fields are evaluated at the binding. A separate
`let receipt = invoke(task, Resume())` supplies its last argument and
runs the producer. The instrumented case prints `20 33 44 45 42` in order,
so running a task at bind time or evaluating the capture twice fails.

A singleton enum with one empty constructor uses an internal scalar marker.
Submitting an Int where Access is required still fails. The original flow
checker rejects a raw Proof in place of Work, dropping a task, using it
twice and consuming it along only one branch. This general local expansion needs a known
global producer with a linear product as its first argument and explicit
bind and invoke statements.

[TaskFlow](../../tests/resources/portable/taskflow.rs.wvl) goes further
for the pool’s specific one-use seal. Its checked body must consume the
original linear payload and return it unchanged on a singleton token.
For that shape a task may cross a helper return, a second helper and a
branch join before invocation, or be passed directly as an argument.
The trace uses a lease as input to `bind(unlockTask, linear(t(Resume())))`
and prints `20 22 30 42`. Four negative builds check reuse, abandonment,
a one-sided branch and the wrong access token. A function that changes
the generation gives 43 on JS. The other targets must refuse to forward
it as an unchanged receipt.

The scalar profiles still lack arbitrary delayed function parameters and
worker dispatch. The JS pool tests exercise the complete dynamic queue
and a deliberately weakened completion law.

## Repeated reads of a sealed receipt

[LeaseTrace](../../tests/resources/portable/lease.rs.wvl) uses the pool’s
`Lease`, `Access`, `reveal`, `issue`, `blank`, `generation` and `slotOf`.
The test extracts those definitions and exports `reveal` locally to
check a direct partial application too. A checked pure function that
simply returns its captured product, given a singleton access token,
can carry that product’s original fields through a helper. The compiler
checks the defining body and the actual nominal token. It preserves the
order of captured values and can expand a direct return of another
validated producer. This is how `blank` calls `issue`.

The trace checks a repeated ticket, a stale generation, a conditional
selection, a blank ticket and a distinct live pool with the same label.
Its output must be `1 20 22 30 42`. A raw integer fails as an access
token. A different function of the same type, a producer that changes
the generation and a computed access token with an observable effect
are not eligible. Those three controls execute on JS, where the effect
must print 66 before 42. The other scalar toolchains must reject them
before creating an artifact.

## Local stamp snapshots

[StampTrace](../../tests/resources/portable/stamps.rs.wvl) uses the pool’s
actual `Stamps = Map<Int, Int>` declaration. A local empty map starts at
version zero. Each `put` evaluates its parent, key and value in order and
creates a new version. Previous snapshots and sibling branches keep their
own history. A lookup follows the newest matching key along the chosen
version’s parents. The compiler skips unrelated writes when the path is
known, or walks candidate updates using the selected version at runtime.
An absent `get` emits a checked failure before its value can be used.

The trace must print `3 20 4 33 3 22 30 3 3 42`. It checks computed keys,
overwrite, a stale generation, a previously written sibling slot and a
fork from an older snapshot. Separate entries check empty and missing
keys, a key present only on the other branch and a fault in the key
before evaluating the value. The backend’s trap text can vary.

[GuardedStamps](../../tests/resources/portable/lookup.rs.wvl) checks the
pool’s `if has {get} else {fallback}` shape. It requires the same snapshot
and a repeated variable or literal key. Calls in both key positions
could have effects, so they cannot collapse into one lookup. The fallback
must run only on a miss. A missing lookup in a producer must still trap
even when the caller reads a different field of the returned pair.

Removal records a version that ends a matching search with no result.
It cannot expose a value written earlier. The length counts a write only
when lookup of its key returns that exact version. The test checks
overwrites, removal, divergent snapshots and the length before and after
removal. This length calculation can emit quadratic code in the number
of preceding updates. Normal target frame limits still apply.

This lowering covers direct local `empty`, `put`, `remove`, `len`, `has` and
`get` operations at let bindings and scalar lookup results. It accepts
local references and selection between existing snapshots. It does not
yet implement map parameters, maps embedded in larger products, iteration
or the live queue on the scalar targets.

## Pool claims in local maps

[ClaimTrace](../../tests/resources/portable/claims.rs.wvl) uses the actual
`Claims = Map<Int, Claim>` declaration, a live lease and the unmodified
`deadlineSample` and `mustRetire` functions. The claim stores generation,
deadline and last observed time. The trace exercises replacement,
a stale generation, an exact deadline and a clock that moves backward.
The required output is `2 7 41 11 30 2 42`. A separate run mixes both
map widths at key 1, removes the claim and reads the earlier version.
An absent field projection and a trap before an unused field must fail.

The `bySlot` entry also uses the pool’s exact
`Claims_has(xs, slot) && Claim_generation(Claims_get(xs, slot)) == generation(t)`
guard. A hit authorizes reads of the same local snapshot at the same key
inside the right operand of `&&` or the true arm of an `if`. The false
arm, a different map or key, and effectful repeated key computations
cannot rely on that guard. A missing entry skips a deliberate fault in
the right operand.

A map value can be a known product of integer fields. A direct getter
such as `Claim_generation(Claims_get(xs, slot))` checks the key once,
including when it fails. The compiler verifies the number and types
of all fields before accepting a write. A product containing a live
`ResourceId` cannot be lowered as an integer tuple. These checks exercise
the claim data and policy. They do not start a worker or implement the
entire queue on the scalar targets.

## Waiting requests and queue handoff

The [vector trace](../../tests/resources/portable/requests.rs.wvl) and
[handoff trace](../../tests/resources/portable/dispatch.rs.wvl) use the
pool's actual `Requests = Vec<Int>` declaration and `PoolProtocol` decisions.
Two bounded copies apply the same `keepWaiting` rule as `copyNext`. A
[separate program](../../tests/resources/portable/live.rs.wvl) opens a
one-slot queue using the complete `ResourcePool` module on the JS runtime.
With one active lease and requests 20 and 22 waiting, the programs compare
the next grant's ID, generation, waiting count and held count after cancelling
20, 22 or the absent request 30. The reference verifies draining and closure.
Selecting the last remaining waiter changes only the third result.

The portable lowering tracks each strict local vector's version and length.
A new push stores the parent length as its key. An immutable replacement
evaluates both arguments once, checks its index and keeps the same length.
Aliases preserve prior snapshots. A branch can choose existing snapshots or
conditionally push one element. Its condition is evaluated once and an
unchosen append cannot run or trap. The tests include ordered console
effects, a failing replacement, empty reads and both index boundaries.

This is a bounded handoff test. Recursive copying, arbitrary-length queues
and the full owner callback lifecycle still require the JS runtime. The
[negative tests](../../tests/resources/portable/requests.sh) reject vectors
of booleans, resource identities, records or vectors, passing or returning
vectors across function boundaries, nested push expressions and an append in
both arms. These restrictions apply to the portable lowering. JS retains its
general vector runtime.

## Comparing status messages on binary targets

The portable [status tests](../../tests/resources/portable/status.rs.wvl)
use the pool's actual `refusal` and `receiptRefusal` functions and their
contract. They cover seven distinct refusal messages, a contract violation,
empty text, NUL, Unicode outside the BMP, equivalent escape spellings and
distinct combining sequences. They also compare equal values from different
modules.

For a closed executable on Wasm, arm64 macOS or x86-64 Linux, the compiler
assigns each distinct decoded sequence of Unicode scalars a private number.
The table spans the whole checked program. Conditional selection, copies,
private procedure calls and equality preserve the distinction between every
such sequence. The table uses all the scalars as the key. Decoding uses the
same routine as hosted code generation. No public function signature or
library interface can expose the numbers.

The binary targets still reject a `Text` entry result and dynamic operations
such as concatenation, slicing, indexing, length or character conversion.
The [negative tests](../../tests/resources/portable/status.sh) compile these
separately and check that no artifact was written. Comparing text with an
integer fails type checking on every target. Hosted targets retain strings.

When a primitive consumes or produces dynamic text, the compiler keeps
the original typed program for diagnostics. This prevents a branch from
mixing a text value with an internal literal index. Run
`bash tests/targets/adversarial.sh "$WVL" wasm arm64-macos x86_64-linux`
to check that `Runes.wrap` reports an unsupported signature without
writing an artifact.

## Completing a grant from a dispatch

[DispatchTrace](../../tests/resources/portable/dispatch.rs.wvl) uses the
original `Report` and `Dispatch` declarations with their status strings,
Boolean flags and `Lease` fields. Their definitions and the seal functions
are extracted from the pool source. Once the compiler verifies a seal body,
it revisits dependent product declarations. A generated field getter may
recover a receipt from a local record. The [negative controls](../../tests/resources/portable/dispatch.sh)
include a same-signature closure that alters the generation. It returns
43 on JS and fails compilation on the scalar targets. Passing an integer
for the stopped flag and consuming a task twice fail on every target.

The test compares the complete JS queue to a bounded sequence of portable
decisions. The queue hands off, claims a task with deadline 50, stops new
admission, and completes the task. Each portable run reads the granted
lease out of the event, records its claim, transfers the proof to a one-use
task, checks identity and generation, and applies the deadline rule.
Completion at 49 returns the slot in each of three schedules. Completion at
50, 51 or without a timestamp retires it. The sign of the observation
records retirement. Its magnitude records the granted ID, generation and
queue counts. The reference independently checks final shutdown and no
pending or held work.

This exercises real record layouts and the pool's decision functions.
The portable test spells out the bounded handoff and claim. It does not
compile the full recursive queue and callback-driven `Owner` on native
targets. Native dispatch tests require stack-passed arguments since even
a single dispatch contains nine scalar fields after flattening.

## A local queue record with snapshots

The [local queue test](../../tests/resources/portable/localqueue.rs.wvl)
uses the original `Queue` record. The handoff test above now withdraws
requests through `Queue_pending` and `with_Queue_pending` and records a
claim through `with_Queue_claims` before checking it through `Queue_claims`.

A local record can carry supported map and vector snapshots. A map field
retains one version reference. A vector field retains both its version
and its length. The record constructor and generated updates accept a
named local snapshot. Reading a collection into a fresh local restores
these references. The compiler marks version fields separately from
ordinary integers. A version refers only to the writes in its own
procedure. An enclosing record therefore cannot travel through a helper
signature, return recipe or map entry.

The tests read a prior snapshot after writes to its successor, check
observable argument order and choose a record using one dynamic test.
Removing an existing claim must trap on a later lookup. Replacing a
nonempty request list with an empty list must trap on index zero. The
[compile controls](../../tests/resources/portable/localqueue.sh) reject
moving records with local snapshots between functions, returning a product
derived from a snapshot parameter, nesting a vector construction directly
inside the record, storing such a record in another map, and substituting
a vector with an unsupported element type. JS retains its general runtime.

## A complete state record in one procedure

The [manual pool oracle](../../tests/resources/portable/manual.rs.wvl)
uses `openPool`, `checkout`, `release`, `probe`, `shutdown` and `finish`
on JS with the entire library. It checks both generations of slot zero in a one-slot pool. The
first return succeeds. Releasing the same receipt again reports
`returnedAlready`. After another checkout the first receipt reports
`stale` while the second reports `live`. Releasing the current generation
allows a clean shutdown.

[StateTrace](../../tests/resources/portable/state.rs.wvl) runs the same
schedule in one procedure. It uses the original `State` declaration,
including its nested queue, report, lease, live identity and stamp map.
The trace checks transitions with `PoolProtocol` and reads earlier state
snapshots after subsequent updates. The harness compares the two generation
numbers packed as `100 * first + second`. Forcing the second generation to
reuse the first must change the result from 102 to zero.

The state layout occupies 18 scalar fields. The extra two fields are
available only to local records that contain snapshots. The ordinary
record ceiling remains 16. The [boundary checks](../../tests/resources/portable/state.sh)
reject a helper with a state parameter, a state result, a linear state
or a helper relaying its one-use owner on the scalar targets. A 19-field local
record is also rejected. The JS runtime can execute these five programs.
No target accepts the full state as an executable entry result.

## Moving an owner in one frame

The manual trace also extracts the actual `Owner`, `Token`, `unlock` and
`seal` from the pool. It seals the initial state, consumes the owner,
then seals the second generation, moves its owner into another local and
consumes that binding. It reads the nested live identity, report, lease,
stamp map and pending requests after opening.

The compiler recognizes the checked structure. A pure two-argument function
must take a linear product and a nominal singleton access token and return
exactly the consumed product. Its companion takes the unwrapped product and
must bind that validated function directly to its linear argument. Both
bodies expand at a strict binding in the same frame. This does not create
a callable function interface for transporting map or vector references.

The [controls](../../tests/resources/portable/owner.sh) rename the module,
functions, access token, constructor and both ownership types. The result
must stay 102. Changing capacity either while capturing or opening the
state makes the JS trace return zero and fails scalar compilation. All
targets reject a wrong access type, consumption through the previous alias,
a second use, a dropped owner and divergent branch consumption.

The boundary is the public one-use `Owner`. The raw `State` record remains
private to the pool and its implementation can retain immutable snapshots.
The harness temporarily exports it only inside its disposable test module.
It makes no claim that raw state snapshots are linear.

## Opening through the public pool functions

[OpenTrace](../../tests/resources/portable/open.rs.wvl) calls the original
`openPool`, `modelPool`, `openQueue` and `modelQueue` through the real
`start` and `initial` helpers. It checks distinct live identities, equal
replays, capacities, manual and queue limits, empty maps and waiting
requests, the ready report and its blank receipt. The
[extraction](../../tests/resources/portable/open.sh) includes their original
declarations and bodies. It omits unrelated procedures and exposes the
private layouts to the test consumer only.

The compiler expands a checked tail call to an already verified one-use
producer in the caller. Preconditions remain ahead of its body. Empty
collections start at local version zero. A nested zero-argument receipt
can supply only literals, a replay marker and references to earlier
constant bindings. This includes the small negative slot in `blank`.
The compiler checks unused bindings too. A deliberate divide by zero in
that default traps on JS and disqualifies scalar expansion. All nine
targets return 42 on the original code and trap on negative capacity,
an oversized queue and a stricter inner precondition.

### Original function inventory

Run the [inventory](../../tests/resources/portable/inventory.mjs) from
the repository root after rebuilding the compiler.

```sh
node tests/resources/portable/inventory.mjs "$out/wvl" wasm
```

The first row compiles the unchanged 61-function pool with the public
manual consumer. Subsequent rows keep all original types, the full
protocol, the named function, transitive function references and the
unchanged `reveal` and `unlock` witnesses for lease and owner layouts.
Reference collection conservatively follows identifier spellings after removing
strings and comments. Each slice uses a neutral entry point to exercise
the compiler's whole-module checks. The columns give the root name,
number of included functions and compiler result. These rows count
compilation only. The live oracle and execution traces above provide
separate behavior checks.

The default Wasm inventory now accepts 59 of the 61 slices. Retaining
`unlockTask` alongside `unlock` and `reveal` brings that to 61 of 61.
Only `completeAt` and `complete` need this additional witness. They
consume tasks without constructing one. Both configurations keep
the public module unchanged.

```sh
node tests/resources/portable/inventory.mjs "$out/wvl" wasm --witnesses
```

The unchanged module compiles together with the manual consumer.
That application returns 102 on all nine targets. A compiler can accept a
declaration as a checked template and reject an unsupported call site.
The manual API and the complete FIFO consumer each have a separate
execution check on all nine targets.

| Group | Accepted functions |
| --- | --- |
| Identity | `sameScope`, `samePool` |
| Seals | `unlock`, `seal`, `reveal`, `unlockTask` |
| Lease | `issue`, `generation`, `slotOf`, `blank` |
| Opening | `openPool`, `modelPool`, `start`, `initial`, `openQueue`, `modelQueue` |
| Refusal | `refusal`, `receiptRefusal`, `note` |
| Local collection access | `stamp`, `changed`, `pending`, `event` |
| Receipt decisions | `validate`, `checkout`, `release`, `probe`, `assign`, `available` |
| Completion with the task witness | `completeAt`, `complete` |
| Direct workers | `delegate`, `claimTask`, `claimUntil` |
| Claim readers | `claimed`, `timedOut`, `observeDeadline`, `checkDeadline` |
| Returning a slot | `quarantine`, `give`, `resolve`, `settle` |
| Stable filtering | `without`, `copyNext`, `cancel` |
| Queue admission | `admit`, `submit`, `handoff` |
| Observers | `inspect`, `inspectState`, `inspectOnce`, `inspectQueue` |
| Mode checks | `manual`, `queued` |
| Closing | `finalReport`, `finish`, `shutdown`, `dispatch`, `finishQueue`, `stopped`, `stopQueue` |

[Worker handoff](../../tests/resources/portable/worker.rs.wvl) uses
the original queue functions in a test module that exports `assign` and
`delegate`. It calls a named worker with the updated owner and one-use
task, checks both deadlines and untimed delivery, and verifies the
returned and retired outcomes. It checks Console argument order, a
division trap only on the selected branch, failure before delivery on
a missing grant or invalid deadline, and rejection of a second task use.
JS can pass a callback alias. The scalar targets require a direct named
receiver with two linear receipts and exactly one completion.
They statically link the receiver and verify the relay and delegation
bodies, preserving the original preconditions. No function pointer
crosses the portable boundary.

[TaskChecks](../../tests/resources/tasks/main.rs.wvl) opens a live queue,
submits a second request and tries to retire the slot with the plain
lease after assignment to a worker. This must leave ownership with
that worker. The first task returns its slot to the second request.
That task retires the sole slot with another request still waiting.
The original program returns 42 on a stopped, empty queue.

A successful search over a proven capacity of one has exactly one
possible index, zero. The scalar backends preserve every search step,
predicate, increment and final success requirement. Only after that
last check can the result use zero. [Search controls](../../tests/resources/portable/scan.sh)
include negative, overflowing and exhausted starts, larger capacities
with nonzero answers and malformed range and progress checks. Before the private-copy
pass, the Wasm task test used 4,974 temporary and 1,074 emitted operations.
It exceeded the existing temporary budget when either the singleton
result or the helper links below were left unknown.

A worker may forward the new owner to an already checked
listener. Lookup defers unresolved receivers until the next declaration
pass. A cycle cannot register. Delegation resolves its helper calls
in the declaring module before a receiving worker reasons about the new
state. Receiver captures can include a reusable receipt projected by
a generated getter on a local. [Controls](../../tests/resources/portable/real-tasks.sh)
check a broken receiver precondition, duplicate completion, cyclic
handoff and replacing the projection with an arbitrary identity helper.

```sh
"$out/wvl" run --target wasm --entry TaskChecks.main \
    stdlib/resources/pool_protocol.rs.wvl stdlib/resources/pool.rs.wvl \
    tests/resources/tasks/main.rs.wvl
```

[Full observer check](../../tests/resources/portable/observer-boundary.sh)
runs a smaller live case with three absent cancellations before the
first real grant. Its worker returns 20101 and -20101. The unmodified
six-function caller must also run on all nine targets. The three request
paths give 22201, 20201 and 20211 before expiry and their negatives
upon retirement. The first two paths withdraw one of the pending
requests. The third leaves both waiting. Before the private-copy
pass, 5,989 temporary Wasm operations compacted to 2,089.
The same entry previously needed 7,730 and 3,830 respectively, close
to the limits of 7,800 and 3,900.

Run the unmodified consumer directly with a rebuilt compiler.

```sh
for entry in QueueReference.main QueueReference.timed
do
    "$out/wvl" run --target wasm --entry "$entry" \
        stdlib/resources/pool_protocol.rs.wvl stdlib/resources/pool.rs.wvl \
        tests/resources/portable/live.rs.wvl
done
```

#### Proving transition choices

The compiler retains the condition and evaluates it in the original
position, including every argument, precondition and arithmetic check.
It may omit an arm only if the other arm is certain on normal return.
For example, after shutdown the completion decision can return a slot
or retire it. Neither result can grant a new request. At runtime the
code still decides which of the two outcomes applies.

The proof follows lexical scalar bindings and qualified links to pure
Int and Bool helpers with at most eight flattened arguments, one expression
body, up to four preconditions and at most 128 checked operations.
The analysis tracks an exact value or two possible integer values.
A comparison can exclude an alternative only if the sets are disjoint.
It recognizes literal comparisons, Boolean operations and conservative
signed arithmetic. Addition and subtraction require both operands
within one million of zero. No arithmetic is removed from the program.

A decision may examine 1,024 operations through eight levels of helper
calls. A unique earlier binding can be followed through at most 64
copy steps. A repeated name requires a lexical lookup through at most
1,024 preceding roots. The immutable index groups names by length
modulo 64 and always compares the complete name. A wide call reserves
work for later arguments and the callee. Unknown results
keep both guarded arms. Existing constraints on admissible transitions
still apply to the entire declaration, even to an unreachable arm.
[Control cases](../../tests/resources/portable/proved-choices.sh)
exercise a renamed helper with the opposite predicate, a failing
precondition, overflow before a known result and short circuiting that
avoids the same overflow.

[The live queue](../../tests/resources/queue/main.rs.wvl) exercises
a different listener chain. Cancelling request 2 hands the slot to 3.
The old ticket cannot retire that slot. Returning the new ticket and
closing the queue yields 42.

```sh
"$out/wvl" run --target wasm --entry LiveQueue.main \
    stdlib/resources/pool_protocol.rs.wvl stdlib/resources/pool.rs.wvl \
    tests/resources/queue/main.rs.wvl
```

The proof can follow projections of plain products and a pure reusable
receipt getter whose entire lowered body reads one input column.
It recognizes two reads of the very same evaluated fresh resource by
its lexical binding. Separate calls have distinct roots. Equality of
different fresh roots remains unknown. A branch with different possible
origins retains its runtime check. The proof also distinguishes a fresh
root from the replay marker. Calls, preconditions and runtime identity
comparisons still run.

[Queue controls](../../tests/resources/portable/real-queue.sh) change
the cancelled ID, then shadow the generation function with a local
callback. The first returns zero. The second returns zero on JS and
is refused on the scalar profiles. A private test copy exposes the
key and ticket constructors for [two pools with matching labels, slots
and generations](../../tests/resources/portable/identity-branch.rs.wvl).
A conditional and two separate allocations verify that only the
matching identity may retire the slot.

[Nested submissions](../../tests/resources/portable/queued-pair.rs.wvl)
use the same two statements as the original `held` listener. The test
compares them against the checked-in source. A public replay queue
serves the initial request. The two nested arrivals then wait. Cancelling
20 or 22 leaves one waiter, and cancelling 30 leaves two. The closed
live queue retains no requests. A separate live owner with a held lease
fails the terminal guard. Nested owner calls accept locals and literals
after the owner. A pair of printing ID calls runs in source order on JS
and is rejected during scalar compilation.

[Admission](../../tests/resources/portable/admission.rs.wvl) runs the
unchanged queue functions through six paths, checking status, ID, held
and waiting counts, ticket generation, slot and stopped state. A changed
search origin makes the grant trap. The identical bad search stays
inactive when busy, full, closed or invalid. The 20-slot and 35-slot
scans now return the correct ID. A 128-slot scan still exceeds the
frame budget.

The compiler indexes an acyclic transition from a checked state or
one-use receipt and selected scalar, lease or vector arguments to
another receipt. Arguments and local bindings run once in declaration
order under the original lexical links. A choice has at most four leaves.
One search, filter or projected write costs one unit. A call costs
one plus the cost of its checked destination. Branching costs at most
four units with one additional enclosing decision allowed.
When two branches both call another transition, both destinations
must be distinct terminal stages of cost one. This rule rejects a
duplicated continuation even on an inactive path. The backend keeps
computed operations and preconditions inside the selected branches, then merges
the resulting record fields. Each stage still requires local snapshots
and a proven scan bound. The scalar planner permits at most 3,900
emitted operations. Native frame limits include the parameters as well.

[Public worker](../../tests/resources/portable/public-worker.rs.wvl) runs
the unmodified module with `openQueue`, `submit`, `claimUntil`,
`completeAt` and `finishQueue`. The callback and caller deliberately
reuse local names. The successful call prints 7, 1, 41, 42 and returns
42. Expiration takes a division trap in the worker. A refused submission
fails the claim precondition before entering that worker.

[Listener handoff](../../tests/resources/portable/public-handoff.rs.wvl)
passes the output of `submit` directly to `inspectQueue`. A named
listener captures the current time and expected request ID. It forwards
them with its own immutable `Dispatch` to the named worker. The worker
observes the grant, then checks the completion report. Three successive
calls alternate on-time, expired and on-time completions with different
request IDs. A separate direct worker receives both an integer and a
Boolean. A missing grant traps before delivery.

A worker can receive up to four explicitly supplied immutable locals.
Each must be a scalar Int or Bool, a supported plain product, or a
reusable receipt without collection snapshots. An expression such as
`now + 0` must first be assigned to a local on these scalar targets.
The negative control shows that JS accepts the expression directly.
The listener receives a guarded report and the owner, then captures
the report and transfers the owner into the claim. No closure pointer
or mutable capture enters the target ABI.

[Reference worker](../../tests/resources/portable/reference-worker.sh)
retains the original `handed` and `worker` functions from
[the queue consumer](../../tests/resources/portable/live.rs.wvl).
A smaller caller opens a live one-slot queue, observes its initial blank
ticket, then submits request 20. The second inspection delivers the first
grant. The listener passes a time, the previous lease and the dispatch
to the worker. Inside that worker, stopping a held queue precedes task
completion and the terminal report. The worker checks the generation
increase, current grant, held and waiting counts and final stopped state.
Times 49, 50 and 49 against a deadline of 50 yield 20101, -20101 and
20101. Requiring a generation jump of two produces -1.

This path allows one outer inspection to capture an immutable receipt
for a checked listener. A bounded owner chain can include transitions
taking local or literal arguments after the owner. Each stage consumes
the previous result once before processing its next arguments. No
partially failed transition may pass through its input as the result.

A frame that would overflow can contain at most 3,900 additional
candidate operations before compaction. At a checkpoint the planner
counts whole scalar copy roots referencing earlier locals of exactly
the same type. It retains every original root index until all collection
versions have been resolved. Only after validating the full postorder
partition can the compiler discard these copies and retarget reads.
Parameters, duplicate local names, calls, conditions, contracts and
compound expressions are ineligible. Retained expression trees move
as a whole, preserving their short circuit and evaluation order.
A nested selection among three scalar locals keeps the exact original
selection without an extra enclosing dummy guard. A computation or
a contract in either arm still needs the guard.

The public worker trace fits in the original frame. A separate negative
test with 3,902 operations consisting of constants, reads inside
additions and the additions themselves still fails. The JS reference
executes that program.

[The vector filter](../../tests/resources/portable/filter.rs.wvl) runs
the original mutually recursive `without` and `copyNext` in a standalone
module. The second entry checks its first read even on an empty input.
A legal end index on the first entry returns the original accumulator.
The checks cover repeated IDs, preserved order, nonzero starts,
nonempty accumulators and the old source vector after filtering. The
same suite renames both functions and the vector type, changes the
linked predicate and exercises a trapping predicate on a live item.

The two functions must alternate, preserve source and key, advance by
exactly one after each read and append only the observed element. Reads
use the immutable caller history. Every source element needs at least
one existing write. The compiler follows prior definitions, version
constants and their parents through both arms of a conditional snapshot.
The read can then ignore unrelated writes without renumbering or
removing any roots. An unknown expression or an exhausted 256-operation
history walk restores the full scan. The check filters a conditional
snapshot after 65 unrelated writes and verifies a later read of the
unrelated vector. Filtering all 65 writes themselves still fails.

The compiler guards predicate calls by the actual length and refuses
more than 64 candidate writes or an expansion over 3,900 emitted
operations. JS keeps ordinary recursion. The other targets reject a
cycle that skips the end check, a zero increment or a changed source.

[Cancellation](../../tests/resources/portable/cancel.rs.wvl) chains
a real busy-slot submission into withdrawal. A second trace cancels
one request twice, checking the original and remaining IDs in order.
The tests change the status literal and present a manual owner to
the queue guard. Those paths return a different status and trap,
respectively. These consumers used 2,889 and 3,201 native slots on
Apple Silicon. One local filter counts toward the same expansion
budget as a scan or transition.

[Queue handoff](../../tests/resources/portable/handoff.rs.wvl) moves
the first pending ID into the actual lease assignment. The caller
supplies a locally bound vector. Its version and length remain in the
current lexical frame. A changed read index changes the selected
waiter, and empty input or an invalid slot traps. The scalar backends
refuse an unbound vector expression as the third argument.

[Queue shutdown](../../tests/resources/portable/closequeue.rs.wvl)
distinguishes draining from closed. The checked reset reads the old
held count, binds an empty vector and seals the updated report. Tests
preserve live stamps and the prior vector, run shutdown twice, reject
manual owners and change both the stopped flag and the new vector.
Only an explicit empty constructor is eligible for the reset.

[Retirement](../../tests/resources/portable/retire.rs.wvl) checks the
new stamp after a return, the earlier generation and the state of the
neighbor. Retiring the last slot closes the queue and clears pending
IDs. A changed write key affects the observed slot, a zero generation
traps and a second unchecked write is refused. One direct projected
write consumes the same transition budget as one filter.

[Return decisions](../../tests/resources/portable/give.rs.wvl) run
the unchanged release, grant and retirement paths. A granted waiter
takes generation two, with the old generation still observable in its
original snapshot. A bad read in the handoff branch only traps when a
waiter is granted. The busiest test uses 2,512 native slots.

[Claim views](../../tests/resources/portable/claimview.rs.wvl) compare
a lease with the stored generation under the original presence test.
The absent branch returns false. A mandatory timeout read traps on
absence, even when the caller reports failed cleanup. The tests also
exercise exact deadline, clock rollback, unhealthy completion, and
two immutable snapshots with different deadlines. A changed projected
field changes the answer. Scalar lowering refuses a guard whose key
differs from its lookup.

[Observation](../../tests/resources/portable/watch.rs.wvl) updates
one integer field on a previously checked row. Its variable operands
are already evaluated. The pending and expired reports keep the lease
held, including after a backwards clock sample. The older snapshot
keeps the prior observation. A different destination field changes the
answer and an absent claim traps before mutation.

[Deadline checks](../../tests/resources/portable/deadline.rs.wvl)
validate the ticket before checking the claim. An unassigned slot
returns its own status, an obsolete ticket returns stale and a valid
claim at the exact deadline expires with the slot still held. The
scalar profile requires a variable for the final time argument to the
nested transition.

[Resolution](../../tests/resources/portable/resolve.rs.wvl) reads a
guarded claim inside a strict decision and only evaluates the timeout
when the task branch needs it. The probes exercise manual return,
an already assigned receipt, a stale ticket and exact expiry. Changing
the timeout lookup key leaves an ordinary return valid and fails a
timed return. The largest trace used 3,655 native slots.

[The completion trace](../../tests/resources/portable/completion.rs.wvl)
passes a lease to settlement and a one-use task to timed and untimed
completion. It checks timely success, retirement when time is absent,
inversion of the clean flag and static rejection of a second use.
A checked forwarding entry can pass the receipt directly or open a
task once and rebind its proof through the original identity witness.
Two such entries can wrap the bounded decision without adding branches.
The largest consumer used 3,710 native slots.

State parameters, arbitrary returned snapshots, general callbacks,
worker delegation and the full ownership API still require more
work on the scalar profiles. JS runs the unchanged public module.

## Passing a report and an owner to a receiver

[ObserveTrace](../../tests/resources/portable/observe.rs.wvl) passes
a local owner to the unchanged direct and stateful observers. Each
receiver closes the owner and checks the report. The stateful receiver
also allocates two distinct resource identities. All targets reject
a receiver that closes its owner twice.

The eight scalar profiles recognize the exact opening, resealing and
field selection applied to the same state. They inline a checked named
receiver at a strict binding or final expression. Each argument stays
in that frame. The [controls](../../tests/resources/portable/observe.sh)
change the resealing function, capture a value or route the receiver
through another function. JS supports all three and observes the
changed report. The scalar profiles reject each of these cases.

[One-use receivers](../../tests/resources/portable/observe-once.rs.wvl)
accept an explicit `bind` with a linear Int or Bool before the owner and
report. A direct named function cannot satisfy the once-only parameter.
The checker rejects a second consumption nested inside a helper call.
An arithmetic failure in the captured argument traps before the receiver
runs. These requirements apply to all targets. The scalar profiles
inline a known receiver with one direct capture. Supported captures
include a linear scalar and the paired owner described below.
JS also accepts a captured linear record.

[NestedObserver](../../tests/resources/portable/nested-observer.rs.wvl)
checks the original manual consumer's entry expression with a short
diagnostic receiver. The test compares both entry bodies byte for byte.
For a model owner, the argument trace prints the pool label, capacity,
slot and captured value once, in that order, then returns the captured
value. A failing capacity guard prevents both the slot computation and
capture. The scalar implementation keeps each intermediate owner in a
compiler-generated local instead of evaluating it again for the report.

[TerminalTrace](../../tests/resources/portable/terminal.rs.wvl) calls
`finish(shutdown(release(o, t)))` and separately checks a probe after
release. The probe must report an already returned ticket while the
earlier snapshot retains its original positive stamp. Omitting release
fails the finish guard. The scalar profiles allow up to eight strict
first-argument owner transitions at this binding. The terminal producer
must return a product without snapshot fields. A local function shadowing
a transition has its own behavior on JS and is refused elsewhere.

## Conditional pool inspection

[The original pool smoke test](../../tests/resources/pool/main.rs.wvl)
opens an empty pool and observes its invalid checkout. That comparison
controls creation of a second, live pool. Its observer probes and
returns a lease, then shuts the pool down and checks the generation.
The original source returns 42. The compiler can start a strict owner
chain with a registered constructor taking scalar locals and literals.
A local receiver may advance its owner with checked intermediate calls
before the final report.

The guarded form has one terminal inspection and one scalar literal.
The condition precedes construction. The compiler guards every
computed root, including resource allocation, and each precondition.
[Controls](../../tests/resources/portable/real-pool.sh) select the
receiver in either arm. A bad capacity and a failing receiver guard
trap on the selected path. The identical bad constructor on a skipped
path returns the fallback without raising a failure.

```sh
"$out/wvl" run --target wasm --entry PoolSmoke.main \
    stdlib/resources/pool_protocol.rs.wvl stdlib/resources/pool.rs.wvl \
    tests/resources/pool/main.rs.wvl
```

## Two independent owners

[Incarnation](../../tests/resources/pool/incarnation.rs.wvl) opens
two live pools with the same label, then compares a live pool with
a replay in both orders. Slot and generation agree. Presenting the
other pool's ticket must still report `wrongPool` and leave one held
slot. Releasing the owner's own ticket must close it. The unmodified
entry returns 42. Replacing token identity with unconditional equality
changes the result to zero.

The scalar profiles can move a second independent owner into a direct
`bind` on a one-use observer. Both owner updates are strict and must
receive distinct linear arguments. The bound receiver and its callees
are local to the same module. The receiver closes one
owner and passes the other into a new inspection. It cannot copy,
omit or return either owner. An ordinary partial
application may still capture only reusable receipts.

Each paired call begins with two checked constructors. The inputs can
be literals or already bound scalar values. No owner, collection or
callback passes out. A private frame must validate before folding
simple copies. An input whose name could collide with a private local
is refused before that fold. Each appended frame gets separate names.
A declaration without owner inputs can make up to three direct calls,
each with at most 3,900 raw operations. The parent and any one child
must fit 7,800 together. Appending the folded child must leave at most
3,900 operations in the parent. Four calls are rejected during planning.

[Controls](../../tests/resources/portable/real-owners.sh) include
duplicating, losing and computing a capture. A pair of calls shares a
runtime capacity, first one and then zero. Console markers bracket
both calls. A failed second constructor traps before the final marker.

```sh
"$out/wvl" run --target wasm --entry Incarnation.main \
    stdlib/resources/pool_protocol.rs.wvl stdlib/resources/pool.rs.wvl \
    tests/resources/pool/incarnation.rs.wvl
```

## Two timed deliveries

[QueueDelivery](../../tests/resources/pool/proof/delivery.rs.wvl) submits
two pending requests while a worker holds the only slot. It retries an
overflowed request, cancels by a runtime argument, tries an old receipt
and transfers the slot to a second worker. A stale timer and settlement
must leave the new generation intact. A stop refuses another submission.
The final clean acknowledgement returns the slot only at times in
the half-open interval from 3 to 7. An earlier clock sample, a missed
deadline or a failed cleanup retires it.

The scalar planner follows at most four previously resolved callback
edges. An inspection can bind a receipt directly from its dispatch.
The worker may retain one task across five local owner updates before
its completion. A local can nest two direct transitions. The linear
checker still checks the original function before this planning.

The planner can distinguish an immutable parameter from a literal.
It uses the exact earlier binding and reasons from equality only inside
the matching branch. It can track two alternative small integer values
and check whether both are nonzero. Removing one unknown request cannot
remove both distinct pending IDs. Unknown calls and ambiguous aliases
lose that evidence. Nested arguments resolve in the caller's module.
All calls and preconditions still execute.

A producer inside a large frame can discard its own private copies.
The compiler checks the producer body separately and builds a local
definition index beginning at the first already evaluated argument.
A candidate has to be a unique whole read of an earlier immutable
scalar of exactly the same type. Checked reads with deferred markers
and snapshot writers bypass this pass. The compiler keeps the inputs,
result columns, all computed operations and each precondition. The
same 7,800 transient and 3,900 emitted limits apply. The delivery
trace used 6,963 intermediate operations and emitted 3,063.

[The caller](../../tests/resources/portable/active-delivery.rs.wvl)
checks the final result of all 60 withdrawal, clock and cleanup cases
from the [existing oracle](../../tests/resources/pool/proof/delivery.mjs).
The JS harness also inspects the intermediate event sequence.
[The controls](../../tests/resources/portable/real-delivery.sh) change
the deadline to six, try another stage, and compare two independently
selected inputs. Only the bounded scalar profiles reject the excess
stage.

```sh
"$out/wvl" run --target wasm --entry ActiveChecks.main \
    stdlib/resources/pool_protocol.rs.wvl stdlib/resources/pool.rs.wvl \
    tests/resources/pool/proof/delivery.rs.wvl \
    tests/resources/portable/active-delivery.rs.wvl
```

## Last usable generation

[The original exhaustion test](../../tests/resources/pool/exhaustion.rs.wvl)
starts slot zero one below the maximum signed generation. After one
checkout and release it must refuse the same slot as exhausted. Slot
one still grants its first lease. The result is 42. The
[portable check](../../tests/resources/portable/real-exhaust.sh) uses
the original test's temporary initializer, leaving the pool unchanged.

A local observer may bind its single forwarding call and then inspect
immutable fields and the scalar result. The call is strict. Starting
one generation earlier leaves another live lease at the final close.
That fails the close contract, even though the outer observer would
have discarded the result. Checking the wrong final generation with
the original starting state returns zero.

A sealed product initializer can store one literal pair in an empty
integer map. The compiler records its key, value and version as a
checked write. Forwarding a constructor repositions that version in
the caller's own history. The initializer guard excludes computed
operands, which might trap or perform effects before an earlier field.
A computed value and a two-write initializer pass on JS and are
refused by the scalar profiles.

## Running the original manual consumer

[The manual API harness](../../tests/resources/portable/manual-api.sh)
takes every body used by [the original reference program](../../tests/resources/portable/manual.rs.wvl)
from the pool and compiles the entire seven-function consumer unchanged.
All nine targets run this selection. The full queue implementation is
absent from that selection. The separate `full` inventory row includes
every library body.

The handler chain visits `held`, `freed`, `duplicate`, `again`, `old`
and `current`. The two captured receipts refer to the same slot, one
before and one after reuse. The final result is 102. Swapping the two
generations in that result yields 201. A failing receiver guard takes
precedence over a fault in its body. A local function shadowing the
next callback changes the JS result and fails scalar compilation.

On scalar targets these are statically resolved calls in the same
module. Up to two leading receipt arguments may refer to immutable,
verified locals. Every transfer has one terminal call into a known
shorter chain or closes the owner. Each body has at most 16 immediate
syntax children. Only eight receiver bodies can be joined. The ninth
is a negative control, while JS runs all nine. No branch can duplicate
a chain. Inlining introduces fresh internal names and retains the
original receiver's type trace, guard order and caller's snapshot
history. This run measured 3,511 out of 4,040 frame slots in native
`main` with the arm64 macOS compiler.

## Projecting a queued request vector

[PendingTrace](../../tests/resources/portable/pending.rs.wvl) reads
the original `pending` through both the state and its queue. The
earlier state remains empty, the second contains 20 and 22, and
replacing index zero produces a third snapshot with 19 and 22.
A renamed function passes the same checks. Scalar targets lower
only a chain of generated field selectors from a strict local.
Changing the function to append a request, adding a precondition
or passing a computed receiver invalidates the projection. The JS
controls exercise all three native language behaviors. A vector
still cannot cross the scalar procedure boundary.

[EventTrace](../../tests/resources/portable/event.rs.wvl) exercises
the original `event` replacement. Request IDs are evaluated once and
in order. The old vectors, queue limit, latest request and a stored
claim remain readable after two replacements. Routing the latest
request to the current field changes the result on all targets.

Scalar targets accept a checked, pure replacement with a frame-local
input record, a scalar and a local vector. The replacement record can
read generated fields from the original nested record or use the new
arguments. It cannot make another collection call. The controls reject
a guard that the original replacement lacked and an unevaluated vector
expression at the call site. JS enforces the guard and handles the
computed argument.

[AssignTrace](../../tests/resources/portable/assign.rs.wvl) takes
a slot whose previous generation was 41. The original `assign` must
issue generation 42, preserve the uninitialized and returned snapshots,
and refuse both an invalid index and a slot that is already in use.
The scalar profiles recognize a guarded scalar decision with one
deferred lookup, a checked receipt issue and a single map update.
A second lookup changes the JS result and prevents that expansion.
The [scanner control](../../tests/resources/portable/assign.sh)
finds slot one after assigning slot zero on all targets.

## A bounded search for a free slot

[The original search](../../tests/resources/portable/scan.rs.wvl)
reads each stamp from the caller's snapshot. Its checked shape has
a lower bound of zero and a strict upper bound from a generated
field. The same field supplies the decision's capacity. The current
index is both the decision argument and the lookup key. Success returns
that index, while the sole recursive edge retains the same record and
adds exactly one. Different guards, a step of two and a shifted lookup
are separate [negative controls](../../tests/resources/portable/scan.sh).

Scalar compilation follows immutable aliases to a literal capacity from
zero through 256. A reverse walk tracks which local definitions must
still be proved. The two arms of a selection must resolve to the same
literal. Each shared definition is visited only once and the proof
inspects at most 256 required definitions. The actual selection and
all condition effects remain in place. The
[capacity tests](../../tests/resources/portable/capacity-choice.rs.wvl)
select equal limits, then change just one arm and require a refusal.

The search expands the original decision at most the proven number of
times. Each active step checks the original signed precondition before
its lookup. A match freezes the index and suppresses all subsequent
calls, checks and increments. If no step succeeds the original upper
bound necessarily fails, including when capacity is zero.

The scalar compiler rejects unproven capacities and refuses expansions
that exceed the 3,900-operation planning budget. Neither error emits
a prefix of the search. JS retains ordinary recursion. The tests
cover zero capacity, negative and maximum signed indices, exhaustion,
dynamic bounds, the expansion budget and a match at the last slot.
The three-slot trace with two assignments and four searches measured
1,704 of 4,040 native frame slots on arm64 macOS.

[QueueReportTrace](../../tests/resources/portable/queue-report.rs.wvl)
runs the original `dispatch` and `finishQueue` against a live queue.
Both preserve the current request ID and the length of the pending
vector. A scalar report can contain generated projections and one
length of a verified local vector projection. The harness mutates
that length, changing the result on JS and preventing expansion on
the scalar profiles. Passing a manual owner or a live owner holding
a slot trips the original guard on every target. This also checks
the strict evaluation of a binding whose value is never used.

[ListenerTrace](../../tests/resources/portable/listener.rs.wvl)
passes a resealed owner and a computed dispatch to a named stateful
listener. The two arguments use one guarded state. Even a callback
that ignores mode must never receive a manual owner. Removing the
guard allows the manual owner through on JS and prevents registration
of this computed-report path on scalar targets. The computed case
accepts direct named receivers only.

## Probing a receipt without consuming its slot

[ProbeTrace](../../tests/resources/portable/probe.rs.wvl) exercises
the original `probe`. A live slot retains its held count and positive
generation. A returned slot keeps its negative stamp. Stale and
wrong-pool receipts leave the receiver's history unchanged. The report
itself has a blank ticket.

The compiler binds the arguments of a checked scalar reader in order.
One direct argument may look up the current slot from the opened record.
A second nested lookup changes the observed outcome on JS. The scalar
profiles reject the mutant at compilation.

## Checking out and returning leases

[ManualTrace](../../tests/resources/portable/decisions.rs.wvl) calls the
original `checkout` and `release` at strict bindings. It observes empty,
granted, busy, returned, duplicate, renewed and stale snapshots. Separate
owners with the same label cannot exchange receipts. The program tests
the upper slot boundary, rejection of a queue owner and the result of
finishing a drained pool.

The success arm may pass one verified versioned update to the seal.
Its arguments can include a nested receipt producer. The compiler keeps
argument evaluation in source order and validates the column widths.
A refusal leaves the map version unchanged. It never calls the write
helper. A stronger precondition in the test would trap on every refusal.
Strengthening it again to reject grants must trap on the selected write.
The restricted profiles reject an arbitrary conditional closure in place
of the nested receipt.

The five-decision trace in `ManualTrace.repeated` fits the native
4,040-slot limit. The compiler avoids redundant conditionals for bound
copies and literals, preserving guards on calls and computed expressions.
Larger sequences can still exceed the existing native limit.

## Preserving lazy choices between owners

[GuardedOwner](../../tests/resources/portable/arms.rs.wvl) makes two
choices on the same owner history. Each selected arm calls the original
`note` with a valid refusal. The other arm contains an invalid refusal
that must not execute. Both outcomes retain the live identity, held count
and prior slot stamp. Selecting each invalid arm separately must trap
before printing 66. Opening the owner twice fails checking. A different
receiver binding in one arm is refused on the restricted targets.

The compiler evaluates the branch condition once. It guards each
statement including argument bindings and preconditions, then selects
the returned fields under that same condition. Inactive expressions
receive inert internal values. The normal type and instruction checks
still apply to the result.

## Looking up a slot in the caller's state

[HistoryTrace](../../tests/resources/portable/deferred.rs.wvl) exercises
a small owner helper using the real pool declarations, mode check and
stamp reader. It checks fresh, active, returned and untouched slots.
The caller keeps both the active and returned versions and computes one
lookup key with observable output. The helper is a test fixture and
does not add to the original function count.

A local owner update can perform one strict guarded lookup. While
checking the helper the compiler records the computed key, projected
receiver and fallback. During expansion it emits the preceding statements,
resolves the lookup against the caller's actual history, then relocates
the remaining statements. The restricted profiles reject a second lookup.
A computed key or guard cannot be skipped when its result is unused.

## Checking a receipt

[ReceiptTrace](../../tests/resources/portable/validate.rs.wvl) uses the
original `validate` with a real live identity, an independent live pool
with the same label and a slot at the capacity boundary. A strict caller
presents the slot stamp. Live, return, stale, duplicate, invalid and
wrong-pool outcomes must all match `PoolProtocol`. Computing the first
stamp prints 42 exactly once. The final result is also 42.

A pure reader may combine generated projections and other scalar
arguments in a checked call returning Int or Bool. The caller binds
that result at a strict let. A second example returns Bool over an
unrelated record. The scalar profiles reject both a nested call with a
raw frame argument and a mutant reader performing a hidden map lookup.

## Stopping admissions

[StopTrace](../../tests/resources/portable/stop.rs.wvl) calls the original
`shutdown` once and twice on an empty live owner. The status is closed.
After a grant in a model pool, shutdown marks the report as draining,
keeps the held count and slot history, and clears the reported ticket.
Applying manual shutdown to a queue owner traps at the mode check.

The compiler requires a guarded input, one opening of the owner, local
bindings without map operations and a generated field update passed to
a verified seal. A negative control substitutes a map write for the
guarded identity. On JS the new stamp is observable. The scalar profiles
reject that nested update before execution because an additional history
would require another relocation.

## Finishing an owner

[DrainTrace](../../tests/resources/portable/drain.rs.wvl) calls the original
`finish` and `finalReport`. A live pool can finish when empty. If the
report shows a held lease, a replay can still be observed and a live
pool must trap before any later output. A second use of the same owner
fails during checking.

The reader checks its precondition before projecting the requested field.
Only a direct product field without snapshot links may leave this frame.
A pure one-use wrapper can open its owner once and forward the resulting
state to that verified reader. The access value must be the generated
constructor, so the compiler cannot skip arbitrary code at this point.

## Guarding a pool mode

[ModeTrace](../../tests/resources/portable/mode.rs.wvl) calls both original
mode checks. A guarded identity takes the local record as its only
argument, checks its scalar precondition and returns the same binding.
The check runs before any result is available. It preserves the old
slot history and live identity. Passing a manual pool to `queued` or a
queue to `manual` must trap before subsequent output, even at queue limit
zero. The restricted profiles reject replacing the record inside this
helper or testing its map history from another frame.

## Updating a projected integer map

[WriteTrace](../../tests/resources/portable/write.rs.wvl) runs the original
`changed` with a real receipt. Sibling states write the same slot, then
one child returns its lease. The trace checks the original and sibling
versions, another slot in the parent, the new report and the slot count.
Arguments print 1 and 2 once, in order, before the result of 42. Returning
a lease from an empty pool must still fail the `nextHeld` precondition.

The constructor, projected map field and single integer write are checked
before the compiler registers a local producer. During expansion, the
compiler moves that write's key and value under fresh names and adjusts
its version to the position of its key in the caller's history. Binding
the evaluated arguments first preserves their effects. An unrelated
`Page` and `Archive` exercise different names, a computed key and value
and another map field position.

The restricted targets reject a second write, a dependency on a lookup
of the caller's history inside this producer and passing a snapshot
through an ordinary identity function. Only named operands or verified
reusable receipts are admitted as parameters, with the updated frame
first. No procedure argument or result represents the local map.

## Replacing an owner report

[ReportTrace](../../tests/resources/portable/note.rs.wvl) exercises the
original `note` twice. It checks the old and new tickets, held count,
stop flag, status, queue, stamp history and live identity. Every target
must print 1 once while evaluating the new status and then return 42.
A changed body with an unused division by zero must trap on JS and
fail compilation on the restricted targets.

The compiler recognizes a single generated product getter followed by
an update of the same field on the same input. The replacement must
be a constructed product without snapshots. Both the receiver and new
value are evaluated before forwarding their fields to a validated owner
producer. No user function names identify this shape.

## Reading a stamp without exporting state

The opening trace calls the original `stamp` on a fresh owner, a populated
slot, an overwritten successor and a removed entry. It reads both the old
and new snapshots and passes a computed slot to observe one evaluation.
The extra [lookup cases](../../tests/resources/portable/open.sh) use an
unrelated record and map with 22 as the default.

A pure two-argument reader may first project a map from the record, then
test the supplied key, return that key's integer value on a hit or a
literal integer on a miss. The compiler verifies the generated getter and
map operations and both argument references. Only the field offset and
fallback literal are stored. At a strict read of a named local record the
caller performs the lookup against its own version history. No map version
is passed through a procedure signature.

Changing the key, guard or returned value, using a computed fallback,
adding a precondition or passing a computed record prevents that expansion.
The remaining scalar signatures fail compilation. The original compiler
still checks every body, including those with a recognized read.

## Retaining an independent mutable sibling

For Stack and Buffer a direct helper that returns a mutable container
can now tell its callers which formal positions may supply the result.
Previously `first(a, b)` transferred both variables even when the helper
only returned a. A freshly allocated result transfers neither. Summaries
grow to a fixed point, including recursive calls that swap input positions.
An indirect or shadowed call keeps the conservative operand walk.
[Transfer probes](../../tests/resources/aliases/origins.sh) exercise all of
these paths and reject simultaneous use of an original and its result.
This does not infer uniqueness for arbitrary containers of mutable objects.

## An arena and its active writer

Acquiring a WriteLease and ending it can return the same underlying Arena.
Previously a program could hold the original arena and the one returned
by `arena_end` under different names. A write through one was visible
through the other. The origin walk now follows this identity across the
type change when checking a transfer or overlapping arguments.
[The alias probes](../../tests/resources/aliases/arena.sh) cover direct,
indirect and conditional ownership, two independent arenas and reacquisition
from the returned value. Ending a writer also retires the named lease
when the Arena result is observed inside an expression. A helper that
borrows an Arena, obtains and ends a private writer, and returns a scalar
leaves the caller's Arena live. Ending a supplied WriteLease consumes it,
including through a forwarded callback. These are separate summary facts.
Runtime checks still enforce generations and lease validity.

## Arena release and spent checkpoints

The compiler now rejects reuse after `arena_release`. It also retires the
checkpoint argument of `arena_commit` and `arena_rewind`. The same summaries
carry these endings through imported and recursive functions. Passing a
known read-only callback leaves the arena usable. A matching callback of
unknown behavior with State permission is treated conservatively.
[Retirement checks](../../tests/resources/aliases/retirement.sh) cover both
branches, saved callbacks, nested marks and repeated release attempts.

## Matching checkpoints and expression IDs to their owners

The type checker records a local allocation site for each fresh Arena.
Known uses preserve that site through writes, leaves, branches, reads,
checkpoint creation and writer completion. It rejects conflicting known
sites at construction of a branch, child lookup, value lookup, rewind
and commit. [The owner suite](../../tests/resources/aliases/owners.sh)
includes eighteen such compile failures, ten accepted flows and a runtime
control. A helper can require that two formal inputs share an owner.
A returned value can inherit the owner of a known formal input. The
compiler propagates these facts by input position through imports,
recursion and known forwarded callbacks. A helper that chooses its arena
from two different arguments can lack a unique owner, so the generated
program still checks at runtime.

Directly bound checkpoints and freshly allocated nodes also have a local
creation order. [Nested mark checks](../../tests/resources/aliases/checkpoints.sh)
require an inner mark to close before an outer one. Rewinding invalidates
the known nodes allocated since that mark, including after an inner
commit. Allocating a replacement in the same slot cannot revive the old
name. At a branch join a node must be valid on both paths to be read.
The branch itself can either commit or rewind.

Returning a node or mark through a helper preserves its creation order.
An ID allocated before a mark remains valid when moved after that mark.
An ID allocated after a mark stays invalid after rewind, including through
nested calls, an `if` or `cases`. When the branches select different IDs,
the continuation must be safe for each possible origin. Tests cover both
branches in one arena and a helper choosing between arenas. A forwarded
mark must still be the innermost active mark when closed.

Imported and recursive helpers can return fresh nodes or marks and close
a caller’s mark. A possible rewind invalidates later nodes even when the
helper also has a commit path. The compiler tracks this order for a single
checkpoint parameter. Multiple marks passed together do not establish the
order in which a helper will close them.

A branch can be newer than both of its children. Direct branch construction
and known helper calls preserve the separate origins of the left and right
children. Tests put one child on each side of the mark and verify that
only the earlier one survives a rewind. The helper summaries describe
one projection from a formal parameter. Deeper runtime-dependent paths,
unknown owners, generations and stack order outside the known local
history still require runtime checks.

[View checks](../../tests/resources/aliases/views.sh) convert the same
seven programs to rs, py, ml, logo, ex, lisp and law. Every form runs the
valid program and refuses six ownership mistakes before emitting an
artifact. These 49 language checks use the JS runner.

## Language features still missing

The comparisons below refer to the pinned sources. They describe behavior
that a future Wavelet test would have to demonstrate. The reference
languages make different assumptions about proof, runtime and host trust.

| Feature | Source implementation or suite | Wavelet coverage and gap |
| --- | --- | --- |
| Move and reinitialization | Blood checks [fallible refills and exits][refills] and [loop sources][loops]. Rattle's [move and loan walks][walks] permit a slow path for a loan that only conflicts on some paths. | The compiler consumes linear bindings and verifies matching branch exits. Its finite result summaries collect possible source positions. There is no general field-by-field reinitialization, fallible refill or path-sensitive lifetime solver. |
| Borrow duration | Blood [stages argument temporaries][defer] and checks when a held capture escapes. Rattle [tracks escapes][escapes] through typed lifetimes. | Borrowed values may be observed and forwarded. Returned borrows, borrowed record fields and captures that escape are rejected. Wavelet cannot state named lifetime bounds between multiple inputs and a returned loan. |
| Shared ownership | Blood's [Shared][shared] places explicit obligations on an owning reference to shared data. Rattle tests [guard sharing][guards] with scoped threads and independent read and write roles. | A Wavelet loan and a pool receipt have different authority. Holding a receipt gives no general thread-safe reference counting, pinning, weak references, or automatic release on drop. |
| Affine cleanup | Blood's [semaphore][semaphore] can be discarded at scope exit. Rattle [deferred work][deferred] exercises a captured loan that ends even when work is dropped. | Wavelet linear values require exactly one use. The JS grant host tears down streams on scope exit. There is no source type for a user-defined affine object with a compiler-inserted destructor. |
| Cancellation and join | Blood checks [loan release after join][joins]. Rattle's [scoped threads][scoped] join workers that borrow from their caller. | [Worker deadline tests](../../tests/resources/deadlines/) retire a slot only after worker termination. They do not provide lexical task scopes, sendability checking, or a proof that asynchronous callbacks cannot escape their parent. |
| Verification boundary | Rattle's [trust model][trust] separates contracts, verified builds, host assumptions and resource exhaustion. Blood's [effect guide][effects] separates service requirements from their providers. | Wavelet checks declared effects and ownership and runs targeted LawSpec, solver and host tests. It has no complete machine-level proof tying all nine backends to resource semantics. An external adapter can still have unmodeled effects. |

## Standard library features still missing

| Feature | Source implementation or suite | Wavelet coverage and gap |
| --- | --- | --- |
| Channels | Blood's [channel][channel] and [tests][channel-tests] cover bounded and growable queues, multiple senders and receivers, close and drain. | [ResourcePool](../../stdlib/resources/pool.rs.wvl) admits positive increasing request IDs, bounds waiting and hands off slots in order. This queue does not transport general messages or own separate sender and receiver endpoints. |
| Atomic ordering | Blood builds [locks][mutex] and [counting permits][semaphore] on atomic operations. Rattle tests [integer atomic orderings][atomics]. | An opaque owner serializes calls to the pool state machine. This does not define memory order, compare-exchange behavior or data race freedom for shared mutable memory. |
| Mutexes and poisoning | Blood's [mutex tests][mutex-tests] exercise errors and a busy try-lock. Rattle combines read/write guards and one-time initialization in the [shared guard suite][guards]. | [Contention probes](../../tests/resources/contention/) protect open files in one invocation. There is no portable mutex, read/write guard, poison policy or once-initialized shared value. |
| Waiting | Blood's [wait-any tests][wait] combine cancellation, stale handles, I/O and deadlines. Rattle's [promised waits][promises] specify which waiting and lock levels may coexist. | The [queue and deadline policy](../../stdlib/resources/pool_protocol.rs.wvl) rejects stale completion and expired work. It does not multiplex arbitrary event sources or verify a global lock order. |
| Simulation | Blood [exercises a simulated network][sim-net]. Rattle's [condition-variable test][condition] coordinates real concurrent access to shared state. | Wavelet offers replay identities and deterministic transition tests plus real subprocess and database probes. It lacks a general deterministic scheduler and interchangeable network and time providers. |
| Foreign boundaries | Blood [checks the representation of C function pointers][cfn] and uses a [synchronous callback context][ctx]. Rattle describes external assumptions in its [trust model][trust]. | Wavelet checks the declared signature on supported imports. A foreign declaration alone gives no proof about pointer ownership, callback retention, thread affinity or cleanup on exceptional return. See the [I/O inventory](../resources.md). |

## Repeat the checks

Use a beta.12 compiler on PATH and Node 26 from the repository root.

```sh
out=$(mktemp -d)
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$out/disabled"
wvl rebuild -o "$out/wvl"
for suite in callbacks identity exits contention returns callees tasks queue; do
    bash "tests/resources/$suite/check.sh" "$out/wvl"
done
WVL="$out/wvl" bash tests/resources/aliases/check.sh
bash tests/resources/portable/check.sh "$out/wvl"
```

The portable command expects the [target tools](../targets.md) and accepts
a subset of target names after the compiler path. The nine-target run on
Apple Silicon used a local AMD64 Linux image via `WVL_AMD64_IMAGE`.

The callback suite runs the [computed-name tests](../../tests/resources/callbacks/dynamic.mjs)
as well. To isolate them run `node tests/resources/callbacks/dynamic.mjs "$out/wvl"`.

[blood]: https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/std/README.md
[closures]: https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/compiler/own/check/closures.blood
[held]: https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/compiler/own/closure_capture_held_tests.blood#L171
[authority]: https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/compiler/own/check/authority.blood
[once]: https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/compiler/own/check/handle_once_tests.blood#L103
[joins]: https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/compiler/own/linear_service_join_tests.blood
[fd]: https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/std/os/fd.blood
[memfs]: https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/std/test/memfs.blood
[fd-tests]: https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/std/os/fd_tests.blood#L1031
[borrowck]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/compiler/borrowck/README.md
[threats]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/compiler/borrowck/src/loans/threats.rt
[fields]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/compiler/borrowck/tests/fields.rt
[pins]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/tests/dialect/pinned_captures/src/main.rs
[permits]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/library/std/src/fs/file/permits.rt
[same]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/tests/files/same_file/src/main.rt
[transfers]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/tests/files/transfers/src/main.rt
[readers]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/tests/library/readers/src/main.rt
[rt-closures]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/compiler/borrowck/src/closures.rt
[rt-bad]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/compiler/borrowck/tests/captures.stderr
[refills]: https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/compiler/own/check/refills.blood
[loops]: https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/compiler/own/check/loops.blood
[defer]: https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/compiler/own/check/defer.blood
[shared]: https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/std/sync/shared.blood
[semaphore]: https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/std/sync/semaphore.blood
[effects]: https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/docs/guide/effects.md
[channel]: https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/std/sync/channel.blood
[channel-tests]: https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/std/sync/channel_tests.blood
[mutex]: https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/std/sync/mutex.blood
[mutex-tests]: https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/std/sync/mutex_tests.blood
[wait]: https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/std/sync/wait_any_tests.blood
[sim-net]: https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/std/sim/net_tests.blood
[cfn]: https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/std/ffi/cfn_tests.blood
[ctx]: https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/std/ffi/ctx.blood
[walks]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/compiler/borrowck/README.md
[escapes]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/compiler/borrowck/src/loans/escapes.rt
[guards]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/tests/library/locks/shared_guards.rs
[deferred]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/tests/library/threads/deferred.rt
[scoped]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/library/std/src/thread/scoped.rt
[trust]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/docs/THREAT_MODEL.md
[atomics]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/tests/library/threads/atomics.rt
[promises]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/tests/library/promised/src/main.rt
[condition]: https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/tests/library/listening/src/main.rt

## Pool history across helpers after beta.13

[PoolStamps](../../stdlib/resources/stamps.rs.wvl) indexes generation
observations by pool ordinal and slot. Each coordinate is a nonnegative
31-bit integer. The high and low halves are disjoint, and the greatest
address is 2^62 minus one. Use `putStamp(page, key, generation)` to
obtain a new snapshot and `lookup(page, address(key))` to read it.
The replay index uses caller-assigned ordinals. It confers no permission
to release a live lease. The live pool continues to compare its private
ResourceId even when the public ID, generation and slot are identical.

[Composite key checks](../../tests/resources/portable/stamps.sh) cover
old snapshots, overwrites, absent addresses, adjacent keys and rejected
bounds. A changed stride aliases two entries and changes 42 to 43.
[Ownership checks](../../tests/resources/portable/ownership.sh) exercise
the public consumers with the full pool library on nine targets. They
cover valid, stale, duplicate and foreign receipts, invalid worker reuse,
retirement and the timed delivery schedule. Linux ran under emulation.

The portable representation uses immutable integer maps and a checked
pair encoding. Arbitrary record keys for Map and unbounded callback
graphs are outside this result. The existing frame limits still apply.
