# Checked ownership across scalar targets

The [transfer module](transfer.rs.wvl) moves a linear amount between
helpers and passes a linear identity through a recursive call. Its
[caller](main.rs.wvl) takes both branches of a transfer, moves a ticket
to a different local name, and redeems one amount on either path. It
expects the identity to survive every move and a separately allocated
ticket to have a different identity.

The [borrow trace](borrow.rs.wvl) passes a pool identity and generation
as read-only views to [receipt helpers](receipt.rs.wvl). They call the
actual [pool protocol](../../../stdlib/resources/pool_protocol.rs.wvl)
for one slot. The trace reuses two views in the same call, forwards them
through 32 recursive calls, checks a stale generation and a foreign key,
then consumes a linear receipt and detects its repeated return. Reading
the old view still yields the original stamp after the caller computes
a new one.

The [record trace](records.rs.wvl) uses [nominal wrappers](wrappers.rs.wvl)
for the pool identity and the slot stamp. It passes an owned key across
32 calls, rejects a different identity, and checks that advancing the
owned stamp leaves the original value unchanged. An immutable view
reads the new stamp twice.

The [update trace](updates.rs.wvl) wraps an imported stamp inside a
counter and a slot. It updates both integer and identity wrappers,
consumes one slot owner, then reads a view of the updated slot. The
printed values `11`, `22`, `33`, `42` show that the receiver and new
value each run once, in source order. The last `42` is the result.
A second entry divides by zero in the receiver. The compiler must
preserve this fault and skip the replacement's `66` marker.

The [scope trace](scope.rs.wvl) runs the actual `Scope` declaration
and `sameScope` function extracted from [ResourcePool](../../../stdlib/resources/pool.rs.wvl).
It imports the existing protocol for identity comparisons. It checks
replay against replay, both mixed orders, identical and distinct live
keys, linear consumption, borrowed input and a scope stored in a record.
A computed subject prints `17` once before the final `42`.

From the checkout, run the suite with a compiler rebuilt from this tree.
Omit the target names to include all nine targets. The native targets
require the [platform tools](../../../docs/targets.md).

```sh
bash tests/resources/portable/check.sh "$WVL"
bash tests/resources/portable/check.sh "$WVL" go wasm
"$WVL" run --target wasm --entry MoveTrace.main \
    tests/resources/portable/transfer.rs.wvl tests/resources/portable/main.rs.wvl
"$WVL" run --target wasm --entry BorrowTrace.main \
    stdlib/resources/pool_protocol.rs.wvl tests/resources/portable/transfer.rs.wvl \
    tests/resources/portable/receipt.rs.wvl tests/resources/portable/borrow.rs.wvl
"$WVL" run --target wasm --entry RecordTrace.main \
    tests/resources/portable/wrappers.rs.wvl tests/resources/portable/records.rs.wvl
"$WVL" run --target wasm --entry UpdateTrace.main \
    tests/resources/portable/wrappers.rs.wvl tests/resources/portable/updates.rs.wvl
```

## What is enforced

Wavelet's checker tracks a linear binding until it is consumed, passed
or returned. It checks every branch before lowering. The intermediate
representation already removes the linear wrapper from checked expressions.
The scalar backends can now use the same underlying representation in
helper arguments and results for `linear Int` and `linear ResourceId`.
Helper arguments can also be `borrow Int` or `borrow ResourceId`.
Each is an immutable view of a plain scalar. Its holder can read the
value repeatedly or pass the view to another checked helper. The
checker forbids returning a view, capturing one in a closure, storing
it in a collection or record, or borrowing a linear owner directly.
Entry points require an ordinary supported result and no parameters.

A struct with exactly one field can cross checked helper boundaries
as a value, a linear owner or a borrowed input when following its
single-field wrappers ends at an `Int`, `ResourceId` or scope. The compiler
resolves forward and imported types until no new wrappers qualify.
Cyclic types and multi-field records have no scalar representation.

The scalar targets lower a direct constructor or generated
getter to its one operand. They preserve the operand's evaluation and
effects. The compiler indexes actual struct declarations by qualified
type. It checks the nominal types and ownership rules before lowering,
so equal representations do not make two structs interchangeable.
The linear wrapper surrounds the whole record. Storing a linear or
borrowed field inside a record remains invalid.

The generated `with_…` function for each supported field uses a
private helper that receives two values and returns the second.
Keeping the receiver as an ordinary call argument preserves effects
and faults. The compiler shares at most one helper per scalar type.
User-written functions keep their usual call targets.

An enum with one empty constructor and another carrying exactly one
plain `ResourceId` is a supported scope. Binary targets reserve zero
for the empty case. Fresh identities start at one and trap before
wraparound. Hosted targets use typed nulls, a distinct atom or a
reserved symbol that fresh identity allocation cannot return.
The marker is private to the code generator and cannot pass a checked
call expecting a raw identity.

A portable `cases` must name both constructors explicitly, in either
order. A payload binder can read the live key in its own arm when the
subject is a local, including a read or consumption of that local.
A computed subject can use a wildcard payload. Assign the subject
to a local before matching to extract its live key. Other forms fail
closed on scalar targets. The existing checker enforces exhaustive
coverage, arm-local bindings, ownership and entry restrictions.

The script requires all five traces to return 42 on each target. It checks
that compilation fails for escaped borrows, invalid reads, duplicate
use, abandoned values, mismatched paths, raw values in place of owners,
wrong payload types, nested owners, direct comparisons, missing effects,
and invalid entry interfaces. It checks for a diagnostic and the absence
of an output file. The eight scalar backends must also reject helper
signatures involving cyclic and multi-field structs, other enums or
one-use closures.

This is static ownership of checked Wavelet bindings. A raw integer or
identity can be copied before wrapping, after consumption or by
reading an immutable view. These traces cover scalar pool decisions.
They do not run the full stateful pool on these targets. The generated
representation adds no runtime tracking for foreign callers,
and it provides no scheduling, physical cleanup or synchronization.

## Chained pool receipts

Run `bash tests/resources/portable/chains.sh "$WVL"` with a rebuilt compiler.
This uses the complete ResourcePool. A retained receipt survives the return
of its slot and the next checkout. Nine callbacks report the two generations
as 102. Reversing the observation produces 201. A false guard on the first
relay must stop the trace.

The scalar planner charges the sum of the immediate syntax children of
the receivers in a statically resolved chain. Each forwarding site has
one previously checked continuation. The limits are 16 children per body
and 128 total. The frame budget still applies. The 32 extra relay case
exceeds the syntax budget and must fail scalar compilation. JS independently
executes that case. Composite map keys remain outside this test.
