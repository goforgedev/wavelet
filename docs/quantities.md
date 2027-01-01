# Indexed vectors and usage checks

Run `bash tests/verify/quantities/check.sh /absolute/path/to/wvl` with the
Wavelet checkout, Node and Idris 2 installed. This check used Node 26 and
Idris 2 0.8.0 with its Node backend.

## What the test compares

The [Wavelet fixture](../tests/verify/conditional.rs.wvl) uses an input flag
to select the result length. The gate specializes its element type to Bool
and adds the recursive append from the [compiler](../compiler/verify/smt.rs.wvl)
under the same vector alias. It runs the independent [receipt
reader](../tests/verify/conditional_receipt.rs.wvl) over the three choices.
The concrete Bool payload replaces the polymorphic witness's first type
application. The kernel infers the specialized insertion result and reduces
both flag cases. Changing a selector invalidates the prior proof.

The [Idris reference](../tests/verify/quantities/Main.idr) uses indexed
vectors, dependent matching, a measure interface, total recursion, an
erased length argument and a one-use ticket indexed by its state.
The [Wavelet consumer](../tests/verify/quantities/owned.rs.wvl) borrows
the selected vectors twice through a typed callback. Both action cases
consume a pending ticket to produce a settled one. An unrestricted flag
can participate in both the vector computation and the transaction.

The comparison covers all 15 Boolean vectors through length three on
each side and all eight input flag combinations. For each of the 1,800
distinct cases it compares the actual contents and lengths of all four
outputs, plus the signed transaction value. A sentinel preserves length
and leading zeroes. Flipping an inserted bit must break the comparison.

## Erasure and limits

Idris emits a three-argument insertion for the function with a fourth,
quantity-zero index. Wavelet's conditional witness carries the index in the
kernel. The generated web function takes just the vector, choice and bit.
Replacing `proves` with `ensures` loses the proof receipt and preserves the
exact emitted bytes for both the library and its consumer. Removing those
clauses altogether changes the bytes because executable assertions remain.
All three variants must agree on the finite input set.

Wavelet rejects an unbound proof-only result in executable code, a hole,
a missing case, unequal consumption across cases, a duplicated or omitted
ticket, a wrong state, a consumed borrow, a wrong index and a nonadvancing
cursor in the supported recursive proof shape. The Idris checks separately
reject runtime use of an erased index, nonlinearity, omission, noncoverage
and a nonterminating recursive definition.

These checks cover a specific indexed vector fragment. Wavelet's typed
callback and distinct state types implement this protocol directly. The
test establishes neither general dependent source patterns, arbitrary
quantity-zero source binders, automatic type-class resolution nor general
termination checking in Wavelet.
