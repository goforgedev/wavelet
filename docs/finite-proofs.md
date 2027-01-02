# Compile-time postconditions

Use `proves` for a postcondition that must pass before the compiler
emits a program. For example, the following function returns the spare
capacity after a bounded number of slots have been claimed.

```rust
fn spare(capacity: Int, taken: Int) -> Int
    requires { capacity >= 1 && capacity <= 16 }
    requires { taken >= 0 && taken < 16 && taken <= capacity }
    proves { result >= 0 && result <= capacity }
    proves { result + taken == capacity }
{
    capacity - taken
}
```

The [runnable example](../tests/verify/bounds.rs.wvl) uses the same
conditions. Changing the subtraction to addition fails at capacity 1
and taken 1. The checker tries all 256 input pairs and uses the last
guard to exclude overbooked inputs. At least one input must qualify.
Each clause must hold on every qualifying input. An ordinary `ensures`
clause still runs at runtime and never supplies a proof assumption.
The generated program retains proved postconditions as runtime checks.

## Accepted fragment

* Use pure, first-order functions with Bool or Int parameters and result.
  Local bindings, conditionals, Boolean operators, equality, comparisons,
  negation, addition, subtraction and multiplication are supported.
  The Boolean case also accepts local helpers as described below.
  Effects, recursion, division and other types remain unsupported.
  An unsupported operation in a dead branch still fails.
* Supply literal lower and upper bounds on each Int in `requires`.
  Use the parameter on the left, with `<`, `<=`, `>`, `>=` or `==`.
  Separate clauses and top-level conjunctions narrow the search.
  Disjunctions and relations between parameters can filter candidates
  but cannot establish their individual bounds.
* The Cartesian product is limited to 256 assignments before filtering,
  with at most 16 parameters. Integer literals and evaluated intermediates
  are limited to the inclusive interval from −1,000,000,000 to
  1,000,000,000. This keeps even a product within signed 64-bit arithmetic.
  Exceeding a limit rejects the declaration. No sampling fallback runs.
* The [checker](../compiler/verify/finite.rs.wvl) interprets the parsed
  body under each assignment after ordinary type and ownership checks.
  It trusts the parser, type checker and its own scalar semantics.
  It does not prove that a caller meets a precondition or that machine
  code preserves the semantics. The runtime still checks preconditions.

All seven Wavelet views carry `proves`. Use `wvl run` or build a target
to check a declaration. Formatting or converting a source file alone
does not discharge any postcondition.

## Local Boolean helpers

With a compiler rebuilt after beta.13, a Boolean postcondition may
depend on [a local function](../tests/verify/calls.rs.wvl). Calls are
allowed in the guard, local bindings, body and claimed result. The
caller and each helper take one to four Boolean parameters and return
a Boolean. The caller can have one guard and must have one proof.
The compiler checks up to 128 syntax nodes per declaration and up to
512 module entries on this path. Helpers may call other pure functions in
the same module. Each helper must have no contracts or declared effects.
Calls to imported functions, recursion and unsupported expressions fail
even in a branch that never runs.

A [chain of calls](../tests/verify/transitive.rs.wvl) can follow four
edges from the caller. The compiler and kernel each count calls before
evaluating any inputs. Together the caller and all expanded helper bodies
may use at most 128 calls. Two uses of the same helper each count, along
with the calls in that helper. In `f(f(x))` both invocations belong to
the caller. Neither makes `f` recursive.

```sh
wvl check tests/verify/calls.rs.wvl
wvl verify --entry Gate.pick tests/verify/calls.rs.wvl
```

The [finite checker](../tests/verify/finite_calls.sh) evaluates the
actual arguments before entering a fresh environment. The kernel
elaborator independently builds closed lambdas and retains the ordered
applications in the claim. The source audit evaluates formal parameters
by name. [The mutation test](../tests/verify/calls.sh) reverses the
argument order in the elaborator and supplies an incorrect caller.
The generated proof passes the kernel but fails the source audit.
Changing the operator order in a leaf can preserve its truth table and
still require a fresh proof. Replay compares the elaborated terms.

The [seed library check](../tests/verify/seed_calls.sh) appends a temporary
theorem to a copy of [seed.bool](../stdlib/seed/bool.rs.wvl). Two local
wrappers use the original `both`, `either` and `implies` definitions to
check Boolean equality against mutual implication and the complement of
exclusive disjunction. The test verifies `seed.bool.same` in seven views
and exercises `seed.testing`, `seed.integer` and `seed.text` through an
executable and a web module. The theorem exists only in the test copy.
The three consumers exercise the library at runtime. Their bodies are
outside this proof.

```sh
bash tests/verify/finite_calls.sh /path/to/wvl
bash tests/verify/calls.sh /path/to/wvl
```

Use [kernelcheck](kernelcheck.md) to replay closed terms from JSON.

## Separate kernel replay

[BooleanEvidence](../compiler/kernel/boolean.rs.wvl) independently
elaborates a restricted declaration from an rs source buffer into
a dependent Boolean theorem. Run the ordinary compiler first. Select
a named module function with one to four Boolean arguments, a Boolean
result, at most one precondition and a single `proves` clause. The
expression language supports Boolean literals, local names, conditionals,
negation, conjunction, disjunction, equality tests and the local calls
described above.

The theorem asserts that some assignment satisfies the guard and that
every assignment satisfying it meets the postcondition. The elaborator
preserves local bindings and the body as lambda applications. The
witness uses Boolean elimination and reflexivity. Only a successful
kernel check gives a receipt the `kernel-checked` label. Supply a fresh
source buffer, module and declaration to `recheck` for structural replay
and a new kernel check. The budget limits kernel operations. Source
parsing and the independent audit have separate costs.

For Boolean parameters and a Boolean result the replay path also
evaluates the declaration by name for all assignments, up to sixteen
rows. It requires an inhabited guard and checks the postcondition with
the actual local bindings and result. This evaluator shares the source
parser with the elaborator. It builds no kernel terms and calls neither
the compiler's finite proof pass nor generated code.

[The translation test](../tests/verify/rows.sh) replaces the translated
implication with a constant truth. The kernel correctly accepts the
weakened statement. Rechecking the false source rejects that receipt.
This independent audit covers the Boolean fragment only.

The receipt identifies elaborated terms, not original source bytes or
the author. Use trusted, well-formed input. This pass is optional and
does not run during ordinary compilation.

## Reproduce

The example uses the pinned beta.12 compiler as its seed. Use that exact
seed to regenerate the current host transport. Rebuilding directly from
beta.13 retains its previous CLI argument parser, which cannot select
proofs in dotted module names such as `seed.bool`.

```sh
out=$(mktemp -d)
export WVL_STDLIB="$PWD/stdlib"
bash tools/convert/from-beta12.sh wvl "$out/wvl"
"$out/wvl" rebuild -o "$out/again"
cmp "$out/wvl" "$out/again"
bash tests/verify/check.sh "$out/wvl"
bash tests/verify/kernel.sh "$out/wvl"
```

## Two independent signed intervals

The post-beta.13 compiler also accepts two-dimensional affine proofs
outside the finite enumeration budget. For example, this bound covers
more than eight trillion input pairs.

```rust
fn value(x: Int, y: Int) -> Int
    requires { x >= -1000000 && x <= 1000000 }
    requires { y >= -2000000 && y <= 2000000 }
    proves { result >= -7000000 && result < 7000001 }
{
    x + y * (-3)
}
```

The compiler admits a rectangle from independent constant bounds. Each
affine intermediate reaches its extrema at corners. The verifier checks
the four corners for signed overflow, including arithmetic in the proof.
For each permitted comparison, the difference between its sides is affine.
The implementation compares the two values directly to avoid overflowing
that difference. A conjunction requires every member to hold. The
[kernel](../compiler/kernel/affine.rs.wvl) independently checks the source
and proof shape. No interval width or product of widths needs to fit in Int.

A disjunction, inequality of the form `!=`, or multiplication of variables
can hold at the corners and fail inside. These claims stay subject to
[finite enumeration](#accepted-fragment). Run the
[large interval tests](../tests/verify/large_box.sh) and
[receipt checks](../tests/verify/box.py) with a rebuilt compiler.

## Indexed branches

A returned vector's length can depend on a compound Boolean choice.
The [selector gate](../tests/verify/conditional.sh) checks `first && !extra`
and `first || !extra` across all seven views. It compares actual vector
contents, changes the branch condition without changing the length claim
and replays an outdated witness. This extends the indexed-vector fragment.
General user-defined dependent families remain open.

## Checked endpoints of an indexed vector

[Ends](../tests/verify/ends/ends.rs.wvl) demonstrates two ways to read a
vector. A caller can establish that the length is positive, or the function
can supply a fallback for the empty case. For example, with
`type Items = Vec<Int>` the following reads the first item.

```rust
fn first(xs: Items) -> Int
    requires { Items_len(xs) > 0 }
    proves { result == Items_get(xs, 0) }
{
    Items_get(xs, 0)
}
```

The guarded form accepts `len > 0` and `0 < len`. The total form takes a
second parameter of the element type. Both the claim and the body must
return that parameter exactly when the length is zero, and read the same
endpoint otherwise. Use `len == 0` or the positive test in either place.
The supported endpoints are index zero and length minus one. A length
minus two can underflow on a singleton. Even if both expressions agree,
that proof fails.

The source checker verifies the receiver, bounds and selected branches.
The kernel reader independently reconstructs the cases. It orients the
input from the selected end and includes that orientation in the receipt
identity. For a guarded read it quantifies over an arbitrary selected
value and tail. A dependent eliminator returns Bool at length zero and
the element type at successor lengths, so the zero case needs no invented
value of that type. For a total read, vector induction proves projection
with a fallback agrees with testing the length first. This covers direct
endpoint expressions over Bool, Int, UInt, Char and Text. General indexed
pattern matching and arbitrary user-supplied motives remain open.

With a compiler rebuilt from this tree, run from the repository root.

```sh
wvl verify --entry Ends.first --vector Items tests/verify/ends/ends.rs.wvl
wvl verify --entry Ends.lastOr --vector Items tests/verify/ends/ends.rs.wvl
python3 -B tests/verify/ends/check.py wvl
```

The tests also exercise the existing bounded append recursion. They
check a decreasing cursor, equivalent Python syntax, changed receipt
identity, invalid reads and runtime behavior on empty and nonempty inputs.
