# Indexed vectors and checked source claims

A push should increase the length by one and store the supplied bit at the
old length. Both facts can be checked at compile time, for arbitrary input
lengths. The [example](../../tests/verify/vector.rs.wvl) declares its
collection and the postcondition in ordinary Wavelet.

```rust
type Bits = Vec<Bool>

fn checkedPush(xs: Bits, bit: Bool) -> Bits
    proves {
        Bits_len(result) == Bits_len(xs) + 1
            && Bits_get(result, Bits_len(xs)) == bit
    }
{
    Bits_push(xs, bit)
}
```

Returning `xs` fails the length check. Appending `false` instead of `bit`
gets the length right and fails the element check. Reading at
`Bits_len(xs) + 1` fails before the generated program can attempt an
out-of-bounds access. The negative tests also cover a branch that writes
a different bit, an unrelated vector of unknown length, and a record
with hand-written functions named `Bits_push` and `Bits_len`.

## What compilation checks

The [collection interface](../../compiler/interfaces/collections.rs.wvl)
registers the element type in compiler-private metadata when it generates
a vector's operations. Source code cannot introduce that metadata by
defining identically named functions. The [checker][finite] runs after
ordinary type and ownership checks. It accepts this fragment in all
seven Wavelet source views.

* Use a vector of `Bool`, `Text`, `Char`, `Int` or `UInt`. Parameters
  can have the vector type, its element type or `Bool`. Use a single
  `proves` clause. Each vector parameter introduces an independent
  symbolic length. Guarded forms use one or two integer parameters.
* Use parameters, `empty`, `push`, vector-valued local bindings and
  conditionals. Push an element parameter or, for Booleans, a literal.
  Without a conditional index, both branches must have the same
  symbolic length. A branch join keeps each added value only if both
  branches agree on it. A conditional index can select different
  lengths using a Boolean parameter.
* Straight-line lengths normalize to a constant or a parameter's length plus a
  nonnegative literal offset. Accumulated offsets must stay at or
  below 1,000,000,000. This bound applies to offsets, not input lengths.
  Length equalities and conjunctions can be checked without enumerating
  inputs. A lookup of a known element must have an index in the added
  suffix. An input read needs a guard establishing valid bounds.
* The three recursive copy loops below and their checked clamp callers
  also support a vector of a declared record or enum. The qualified
  element name in the vector metadata must also have a layout from the
  [record interface](../../compiler/interfaces/records.rs.wvl).
  Every element moves unchanged. Other proofs over named payloads,
  including arbitrary reads and updates, remain unsupported.
* Unsupported operations fail even in dead branches. General arithmetic
  and arbitrary index expressions remain outside this fragment.

A postcondition is checked when a function is compiled. The emitted
program also checks it at runtime. The proof concerns the behavior on
normal return, assuming well-typed values, immutable vectors and the
specified primitive operations. Host values that violate the interface,
resource exhaustion and correctness of machine code are outside this
claim.

## A length indexed by two inputs and a cursor

[SMT.combine](../../compiler/verify/smt.rs.wvl) copies an unread
suffix onto a destination. The contract lives on this helper in the
verification library. The [append test](../../tests/verify/append.sh)
compiles the whole module and independently replays its declaration.

```rust
fn combine(a: Words, b: Words, i: Int) -> Words
    requires { 0 <= i && i <= Words_len(b) }
    proves { Words_len(result) == Words_len(a) + (Words_len(b) - i) }
{
    if i == Words_len(b) { a }
    else { combine(Words_push(a, Words_get(b, i)), b, i + 1) }
}
```

Both vector lengths and the starting cursor can vary independently within
the guard. At the upper bound the destination already has the required
length. Otherwise the cursor is a valid read position. Pushing one item
and advancing by one preserves the required sum and decreases the number
of unread items. The checker also accepts `i >= 0` for the lower bound
and `i >= Words_len(b)` as the stopping condition.

[Independent replay][evidence] reads the declaration again. It checks
the source and destination identities, both bounds, sum, stop test,
base case, indexed read and direct recursive call. The source is split
at the cursor. The skipped prefix contributes only its length. The
remaining `k` elements form a vector in processing order. The destination
of length `n` is represented newest first. This representation is sound
for the exact loop because the body cannot inspect the skipped prefix.

The kernel computes the result length by natural number elimination.
Its two conversion rules are `more n 0 = n` and
`more n (succ k) = more (succ n) k`. Vector elimination on the unread
suffix constructs a function accepting **any** destination length `n`
and vector of that length, returning a vector of length `more n k`.
The base returns the destination. The step uses the induction hypothesis
at `succ n` with the head added to the destination. The kernel checks
these terms. The interpretation of the source cursor and primitive
vector operations remains part of the trusted translation. An arbitrary
recursive program, general subtraction and a proof of machine resource
bounds remain outside this rule.

[Depends.compare_paths](../../compiler/verify/depends.rs.wvl) uses
this helper to append input equalities to the path assumptions for
two executions. The [dependency test](../../tests/verify/dependency.sh)
runs the actual query builder. It compares two branches that compute
an absolute position. When the input cursor and an unrelated offset
agree, the two outputs must agree. If only the offsets agree, cursors
1 and −2 demonstrate a difference. The kernel proves the vector
length. The dependency verdict separately trusts the symbolic
translation and the pinned Z3 executable.

The beta.12 bootstrap seed cannot check these recursive contracts.
The [bootstrap list](../../compiler/driver/kit.rs.wvl) includes the
scanner and grammar, and omits the optional SMT verification library.
Build the compiler first, then compile this library with the rebuilt
compiler. No special compiler path bypasses proof checking.

## Generated LawSpec lists

[LawEmit.appendSupport](../../stdlib/lawspec/structured/emit.rs.wvl)
emits checked append and bounded copy contracts. The choice uses the
type of the generated vector after applying LawSpec's numeric
representation. For example, both `List Int32` and `List UInt32` become
vectors of Wavelet `Int`. The [projection fixture](../../tests/verify/projection.lawspec)
also covers `List Bool` and the exact-width boundary. A `List UInt64`
contains `Exact` records and keeps the ordinary unannotated helper, as
do nested lists and other unsupported elements.

The [application suite](../../tests/lawspec/units/applications.lawspec)
uses `List Switch`, a vector of an enum. The [collection
suite](../../tests/lawspec/units/collections.lawspec) uses
`List (Pair UInt16 UInt64)`, a vector of a record. Copying that record
does not inspect its `Exact` field. Both suites generate checked
append, copy, take, drop and paired-read helpers. Maybe and Either project
to nominal declarations. The checker can use a layout exported by
an adapter. Importing just the vector alias omits the layout and
fails this rule. If the model depends on handles, the generator
conservatively omits these contracts on direct `Data_` payloads.

The helpers remain private. Their callers and the public model exports
keep their existing signatures. The generator builds from beta.12
because the contracts are text until the generated module is compiled.
Compile fresh generated sources with the rebuilt compiler. The contracts
prove the helpers' lengths and the clamped endpoints for take and drop.
List contents and equality remain separate executable laws.

### Replaying a local element declaration

The kernel can check the same copy term for any element type. A
receipt for a concrete nominal element additionally binds its local
declaration. For an enum the identity includes the ordered case names.
For a record it includes every field name and scalar type in order.
Changing the declaration kind, renaming a member or exchanging members
requires a fresh receipt, even if the alias and function signatures
stay fixed. A comment or a different position for the vector alias
leaves the receipt usable. Older local receipts containing only the
nominal name must be regenerated.

The parser and the translation of this declaration to a receipt label
remain trusted. This check concerns the shape of the element used in
the proof. It does not authenticate a source file or prove the contents
of a copied vector.

### Replaying an imported record field

Supply the provider explicitly to `wvl verify`. The driver checks the
consumer and provider together before passing both source snapshots
to [KernelCommand](../../compiler/kernel/command.rs.wvl). For a replay
on a second consumer, use `--against`. The original provider is reused
unless you also supply `--against-provider`. Each source can use a
different Wavelet view.

The [CLI gate](../../tests/verify/imported/cli.sh) checks the entire
generated source file with its original exports and imports. This
command sequence verifies the private take helper for a list of
pairs, then replays the same proof with both modules in Python syntax.

```sh
tmp=$(mktemp -d)
mkdir "$tmp/in"
wvl spec generate tests/lawspec/units/collections.lawspec \
  --target wavelet -o "$tmp/in/model.rs.wvl"
cp stdlib/lawspec/numbers.rs.wvl "$tmp/in/"
wvl convert "$tmp/in" --to py -o "$tmp/py"
wvl verify --entry LawModel.lawSlice_takeList_Pair_6_UInt16_UInt64 \
  --vector List_Pair_6_UInt16_UInt64 "$tmp/in/model.rs.wvl" \
  --provider "$tmp/in/numbers.rs.wvl" \
  --against "$tmp/py/model.py.wvl" \
  --against-provider "$tmp/py/numbers.py.wvl"
bash tests/verify/imported/check.sh wvl
```

The gate checks append, copy, take and drop. It replays take across
all seven views and tests reuse of the original provider. Both the
consumer and provider typecheck after a consistent field rename, but
replaying the original receipt then fails. An unrelated ill-typed
provider function fails the ordinary source check before replay.

[VectorEvidence](../../compiler/kernel/vector.rs.wvl) also offers
`certifyImported(source, provider, owner, name, alias)` and
`recheckImported(saved, source, provider, owner, name, alias, fuel)`.
Both take two buffers of logical rs source. The consumer starts with a
module, one import declaration and an export list. The proof reader
indexes the following declarations by name. It accepts sibling records,
enums, vector aliases and functions. It reserves variant constructors,
record getters and updaters, matchers and vector operations before
selecting the local helper. Ambiguous names fail even when the competing
declaration follows the helper.

The provider declares its module, exports and one closed record with
scalar fields, followed by any functions. The two modules must differ.
The imported record must occur exactly once in each of the import
and export lists. An additional imported name must identify exactly
one exported function of the same provider. Imported functions cannot
supply the local copy or the selected helper. For copy proofs, at least
one field of the local element record must use the imported type.
Paired reads can also target a primitive or closed local record or
nullary enum when other functions need the provider. The proof reader
checks the provider in that case too and records its identity and
layout in the receipt.

For example, the generated collection helper copies a pair with fields
`first: Int` and `second: Exact`. The gate supplies the complete
[LawNumbers](../../stdlib/lawspec/numbers.rs.wvl) source containing
`Exact { negative: Bool, digits: Text }`. The kernel checks the copy
term for an arbitrary element type. The receipt additionally identifies
the provider module and both ordered record layouts. Renaming a field
in either layout or changing the provider identity requires a new
receipt even when the abstract statement and proof terms agree.

Only the copy fragment is replayed. Parsing declarations and resolving
the imported layout are trusted source translation. Direct users of
these kernel functions must check both modules with the ordinary
compiler first. The receipt does not attest
to unrelated functions, exact arithmetic, or a whole generated model.
A second provider, transitive dependency or imported copy operation
is outside this two-source interface.

### Copying a half-open range

[LawTerms.copySupport](../../stdlib/lawspec/structured/terms.rs.wvl)
generates the copy used by `prelude.take`, `prelude.drop` and list
pattern tails. Here is its contract for a list of signed words.

```rust
fn lawCopy_List_Int32(xs: List_Int32, i: Int, stop: Int, out: List_Int32)
    -> List_Int32
    requires { (0 <= i && i <= stop) && stop <= List_Int32_len(xs) }
    proves {
        List_Int32_len(result) == List_Int32_len(out) + (stop - i)
    }
{
    if i >= stop { out }
    else {
        lawCopy_List_Int32(xs, i + 1, stop,
            List_Int32_push(out, List_Int32_get(xs, i)))
    }
}
```

An empty range can start at the source length. Each nonempty range has
a valid first position. The recursion preserves the end and decreases
the range by one. Independent replay splits the source into a prefix of
length `p`, a copied slice of length `k` and a trailing part of length
`q`. The cursor is `p` and the end is `p + k`. The destination length
`n` varies independently of all three lengths. Only the middle vector
enters the copy induction, producing a result of length `more n k`.
The kernel binds both ignored vectors at their respective lengths.
This rule requires the displayed bounds, sum and direct loop shape.

The two integer parameters can come in either order. In the
[LawSpec partial-application helper](../../stdlib/lawspec/structured/terms.rs.wvl),
`leading(fs, n, i, out)` copies a range of `Field` records. Here `n`
is the end and `i` is the cursor. The checker requires the end to stay
in the same argument slot while only the cursor advances. Independent
replay binds the two lengths in declaration order. For this function
the trailing length `q` precedes the prefix length `p`. The generated
clamped callers below still pass the cursor first. Swapping just the
callee's convention invalidates both caller proofs.

### Clamping a signed count at the call site

The generated implementations of `prelude.take` and `prelude.drop` accept
arbitrary signed counts. Write `L` for the input length. The generated
code computes `p` by choosing zero below zero, `L` above `L`, and the
count otherwise. The two return lengths are `p` and `L - p`. Neither
operator negates the signed minimum.

The checker gets the module declarations from the driver. It checks
the two local bindings, the signed comparisons, the postcondition, the
exact range selected by the caller, and the empty destination. It looks
up the actual callee in the same module and verifies its bounded copy
again. A renamed, later declaration works. A missing helper, imported
signature or unchecked replacement supplies no evidence.

Independent replay also reads both declarations and reconstructs the
callee witness. Two dependent Boolean eliminations distinguish three
regions. Each branch quantifies over all of its natural parameters.

| Encoded count | Input | Required lengths for take and drop |
| --- | --- | --- |
| `-(1+t)` | One vector of length `L` | `0` and `L` |
| `p` where `L=p+q` | Adjacent pieces of lengths `p` and `q` | `p` and `q` |
| `L+1+t` | One vector of length `L` | `L` and `0` |

The first test selects a negative count or a second test. Only the
second test can select an overshoot. The two outside branches build
the forced empty piece. The middle branch allows either piece to be
empty. The postcondition chooses the expected length independently of
the call arguments. Each branch applies the actual copy term to the
selected part and an empty destination.
Its resulting length is `more 0 k`, where `k` is `p` or `q`. This length
does not reduce to a variable `k` by conversion. Natural induction
proves `more (succ n) k = succ (more n k)` for all `n`. A second induction
derives `more 0 k = k`. Equality transport takes the result to `Vec A k`
using the existing kernel rules.

As with the guarded reads, the source translation of the comparisons
and partition belongs to the trusted boundary. The kernel does not model
signed machine integers. This composition rule covers the displayed copy
and the generated clamps and their direct composition below. General
interprocedural inference, text slices and arbitrary unchecked callees
remain outside its scope.

### Rejoining a clamped split

The third law in [collections](../../tests/lawspec/units/collections.lawspec)
compares a list with its first two items followed by its remaining
items. The [reconstruction test](../../tests/verify/rejoin.sh) retains
the generated module as a byte-identical prefix and appends a proof
wrapper in a temporary file. The wrapper takes the actual expression
from `lawCase3` and replaces both copies of the literal two with a
single signed parameter. With shortened names the claim reads

```rust
fn rejoin(split: Int, xs: Items) -> Items
    proves { Items_len(result) == Items_len(xs) }
{
    append(take(split, xs), drop(split, xs), 0)
}
```

The compiler checks the direct call, both copies of the same split
and source, the zero append cursor and the actual local definitions
of take, drop, their copy loops and append. A declaration with the
right type but no checked body supplies no evidence. Each intermediate
list has at most the original number of elements.

Replay partitions the input at the clamped position. Let the prefix
and suffix lengths be `p` and `q`. The two arbitrary vectors in the
middle clamp case cover every such partition, including empty pieces
after negative or oversized requests. Replay applies the two actual
clamp terms at that partition. The right copy returns an accumulator
in reverse order. A vector eliminator puts it back into processing
order and equality transport restores its index `q`. The append term
takes the prefix accumulator and this suffix, starting at zero.
Its type must be `Vec A (more p q)`, the length of the whole input.
The source translation still supplies the correspondence between
signed clamping and the partition.

The proof establishes length only. It leaves element order, structural
equality, `compareExact` and the entire law's truth outside the claim.
The [receipt test](../../tests/verify/rejoin.rs.wvl) separately reduces
an empty example and an asymmetric example at type Bool. The runtime
test compares every returned pair and its order at 490 splits,
including both signed extremes. A reversed expression keeps the
length, but lies outside the supported source form. Giving drop a
different split can actually change the length, and the gate also
checks that counterexample with a runtime assertion.

```sh
bash tests/verify/rejoin.sh wvl
```

### Paired reads under a shared length guard

The [paired-read gate](../../tests/verify/paired.sh) verifies the
generated `lawEqual_List_Pair_6_UInt16_UInt64` in the complete model.
The generator emits the claim directly. With shortened names, the
claim and the two bodies read

```rust
fn equal(x: Items, y: Items) -> Bool
    proves { !result || Items_len(x) == Items_len(y) }
{
    Items_len(x) == Items_len(y) && walk(x, y, 0)
}

fn walk(x: Items, y: Items, i: Int) -> Bool
{
    i == Items_len(x) ||
        (testPair(Items_get(x, i), Items_get(y, i)) && walk(x, y, i + 1))
}
```

An unequal length skips the walk. In the other branch, both lengths
are `n` and the initial cursor is zero. At `i == n` the walk returns
true without reading. Otherwise `0 <= i < n`, both reads are valid,
and `i + 1 <= n` fits a signed index. A false comparison stops the
walk. A true one recurses with exactly this increment.

Independent replay checks both branches of the entry guard. With the
guard true it folds over the left vector in processing order. The
motive for a left suffix of length `k` is `Vec A k -> Bool`. Thus a
nonempty left step receives a nonempty right vector, and the recursive
call takes its tail at the predecessor length. The comparison ranges
over all functions `A -> A -> Bool`.
The [receipt test](../../tests/verify/paired.rs.wvl)
reduces the actual fold at Bool and checks that unequal indexes cannot
typecheck. The runtime test compares lists of up to 32 pairs, changing
each field at every position and trying shorter lists on each side.

This establishes that success requires equal lengths and checks the
walk's reads from this guarded entry. The source match supplies the
link between signed cursor arithmetic, short circuiting and vector
tails. The proof gives no guarantee about other callers of `walk`,
the comparator's implementation or termination, element equality,
or the converse implication. The order of evaluation matters. An
altered caller that checks lengths after walking still satisfies
the implication when it returns, but can access an empty right list.
Both source checks reject it and the gate exercises the failed read
with runtime checks in place of the proof.

The gate also replays unmodified models with `Text`, `Bool`, `Int32`,
`UInt32` and `Switch` lists. Scalar comparison uses direct equality.
The source check fixes both reads at the same cursor on the correct
operands. For nominal elements it requires a local two-argument
Boolean comparison. Direct `Exact` and floating comparisons, nested
lists and models importing their layouts from `Bindings` retain
unannotated comparisons. Independent replay of nominal types is
limited to the element layouts described above.

An external declaration anywhere in a unit can move all generated
data into `Bindings`. The generator therefore waits until the unit
is complete to select the contracts on equality, membership, `any`
and `all`. The [segments example](../../tests/lawspec/examples/segments.lawspec)
compares lists of imported records. The paired test runs that
example, then adds a late external declaration to the application
model and compares all four loop bodies byte for byte.

```sh
bash tests/verify/paired.sh wvl
```

### Guarded any and all

The [application model](../../tests/lawspec/units/applications.lawspec)
compares a captured switch with each switch in a list. The generated
`any` and `all` loops require a signed cursor in the inclusive range
from zero to the length. They stop before a read at the end. The
recursive step has `i < len(xs)`, so the read is valid and adding
one stays in range. A true `any` or false `all` requires at least
one remaining item. With shorter names, the `any` declaration reads

```rust
fn some(v: Item, xs: Items, i: Int) -> Bool
    requires { 0 <= i && i <= Items_len(xs) }
    proves { !result || i < Items_len(xs) }
{
    if i == Items_len(xs)
    {
        false
    }
    else
    {
        test(v, Items_get(xs, i)) || some(v, xs, i + 1)
    }
}
```

The compiler and independent reader check the same local, pure
binary predicate, unchanged capture, exact read and recursive call.
The proof interprets the cursor as the length of an omitted prefix.
It runs a vector fold on the remaining suffix. An empty vector
reduces to false for `any` and true for `all`. On a nonempty suffix
the kernel checks the short circuit and the head implication against
all four combinations of the first and remaining predicate results.
The first hit forces `any`. If `all` returns true, the head matched.

A programmer can request the head property explicitly. On `some`
the following clause checks instead of the compact postcondition.

```rust
    proves
    {
        if i == Items_len(xs)
        {
            !result
        }
        else
        {
            !test(v, Items_get(xs, i)) || result
        }
    }
```

Runtime contract checks execute the expression again. The generator
therefore emits the shorter clause and replay checks the additional
head property independently. The [test](../../tests/verify/predicate.sh)
uses a scratch copy for the explicit clauses and checks that receipts
cannot cross between the two versions. It compares the generated
result and exact read order with a separate reference on every list
of up to six switches, every legal initial cursor and both captures.
Out-of-range starting positions fail the runtime precondition.

These obligations do not characterize every item of an arbitrary
suffix or establish that the predicate terminates. The source match
and the translation of signed bounds remain trusted. The generator
limits these contracts to model-owned data and eligible same-type,
two-argument local predicates. Other signatures retain
the unannotated path. Replay requires a supported element layout.

```sh
bash tests/verify/predicate.sh wvl
```

### Short-circuit list membership

The same gate also checks the generated `lawMember_Switch` entry.
Membership compares a fixed item with each visited element. The
strict guard must execute before the first read and the recursive
step must stop on a match. For a primitive text list the body is

```rust
    i < List_Text_len(xs)
        && ((item == List_Text_get(xs, i)) || lawMember_Text(item, xs, i + 1))
```

Under the same cursor bounds as `any`, a false guard means the suffix
is empty and the result is false. The nonempty branch is the same
indexed fold, with its own receipt label. The proof still treats
comparison as a Boolean relation. It checks the operands and access
order without proving the relation implements the intended equality.

The [membership fixture](../../tests/verify/member.lawspec) exercises
an appended text item, an absent item in a list with duplicates and
a wide integer. The gate checks primitive equality and rejects an
altered comparison in both readers. Comparisons that call
`compareExact` keep their unannotated path. Set membership uses a
separate search operation outside this proof.

## A return length equal to a bounded argument

[Lexer.trim](../../compiler/scanner/lex.rs.wvl) reduces the indentation
stack. The reader requests a depth and supplies an empty accumulator.
The postcondition holds more generally, even when the accumulator
contains unrelated entries.

```rust
fn trim(old: Levels, depth: Int, acc: Levels) -> Levels
    requires { Levels_len(acc) <= depth && depth <= Levels_len(old) }
    proves { Levels_len(result) == depth }
{
    if Levels_len(acc) == depth { acc }
    else { trim(old, depth, Levels_push(acc, Levels_get(old, Levels_len(acc)))) }
}
```

An accumulator of length `n` needs `k = depth - n` additions. When
`k` is positive, position `n` is in range. Each push decreases `k` by
one. To replay this proof the kernel receives an independent initial
destination of length `n` and three parts of the old vector. The
unobserved prefix has length `n`, the copied slice length `k`, and the
unobserved tail arbitrary length `q`. All three lengths vary independently.
The guard is represented by taking the requested depth to be `n + k`
and the original length to be `n + k + q`. This covers every permitted
input. The proof reuses the structural copy on the middle slice. Only
the result length is claimed, since a nonempty accumulator can differ
from the original prefix.

## A return type indexed by a choice

The [conditional example](../../tests/verify/conditional.rs.wvl)
allows a push to depend on a parameter. The two branches return
different lengths for every input.

```rust
fn insert(xs: Rows, add: Bool, x: Text) -> Rows
    proves {
        Rows_len(result) ==
            (if add { Rows_len(xs) + 1 } else { Rows_len(xs) })
    }
{
    if add { Rows_push(xs, x) } else { xs }
}
```

The compiler follows the same Boolean parameter in the body and
in the index. It checks both arms, preserving distinct source lengths.
The declaration can select between two unrelated input vectors or nest
several decisions. A fixed-length vector binding may precede the choice.
The length clause must be a single unguarded equality. Each index
decision must use a Boolean parameter. A constant, an arbitrary
predicate call or another parameter with the same type fails.

The optional replay constructs the family

```text
(A : U0) → (n : Nat) → (xs : Vec A n) → (add : Bool) → (x : A)
  → Vec A (if add then succ n else n)
```

It derives the expected index from the clause and builds the witness
from the implementation separately. Boolean elimination first selects
a natural number. That selection gives the return type of the outer
eliminator at each Boolean argument. The kernel therefore checks the
empty-change arm at length `n` and the push arm at length `succ n`.
The [receipt test](../../tests/verify/conditional_receipt.rs.wvl)
instantiates the abstract element type with `Bool`, supplies an empty
vector and checks both the inferred type and the normalized data for
each selector. This checks a particular source refinement using
existing syntax. Wavelet has no general user-defined family declaration
in this fragment.

## Reading a bounded position

The [checked reader](../../tests/verify/index_read.rs.wvl) returns
a scalar using the same generated operations as vector-valued proofs.

```rust
fn at(xs: Items, i: Int) -> Text
    requires { 0 <= i && i < Items_len(xs) }
    proves { result == Items_get(xs, i) }
{
    Items_get(xs, i)
}

fn installed(i: Int, x: Text, xs: Items) -> Text
    requires { Items_len(xs) > i && i >= 0 }
    proves { result == x }
{
    Items_get(Items_set(xs, i, x), i)
}
```

The ordinary checker looks up the collection alias through the
parameter type and its compiler-generated element metadata. The
receiver, index and stored value are checked by binding. A second
vector of the same type is allowed in the signature. Bounding `xs`
does not justify reading `ys`, and bounding `i` does not justify
reading a second integer, even if both have the same runtime value.
Both orientations of the equality are accepted. The body must be
a direct read or an immediate read of a single direct update. An
out-of-range caller fails the precondition before reaching the read.

### A total byte reader

The standard library's [Octets.at](../../stdlib/compiler/bytes.rs.wvl)
uses a signed index and an explicit sentinel. The compiler recognizes
the following checked declaration in a module with no imports or type
declarations. The two primitive names cannot be shadowed.

```rust
fn at(src: Bytes, i: Int) -> Int
    proves {
        if i < 0 || i >= byte_len(src) { result == -1 }
        else { result == byte_at(src, i) }
    }
{
    if i >= 0 && i < byte_len(src) { byte_at(src, i) }
    else { -1 }
}
```

The implementation tests membership. The postcondition tests its
complement. Both comparisons must use this parameter and this input.
In particular an index equal to the length selects the sentinel.

For this declaration use `Bytes` as the receipt's collection name.
Replay evaluates the two conditions independently on three regions.
For length `n`, the two misses are `i = -(1+t)` and `i = n+t`, for
any natural distance `t`. For a hit the input consists of an arbitrary
prefix of length `i`, a selected natural and an arbitrary suffix.
The reader projects the middle element. The expected result comes
from the separately bound element. The kernel checks their equality
under all these binders. The encoding maps −1 to zero and a byte
`b` to `succ b`. Thus a zero byte cannot stand for a failed lookup.
The proof assumes immutable bytes and the usual length and access
semantics. This rule neither proves byte arithmetic nor exports a
general theorem about signed machine integers.

### A bounded forward byte scan

The [LawSpec converter](../../stdlib/lawspec/dialects.rs.wvl) skips
spaces and tabs at the start of a line. This isolated declaration
adds a guard and an endpoint contract to its existing function.

```rust
fn first(b: Bytes, i: Int, limit: Int) -> Int
    requires { 0 <= i && i <= limit && limit <= byte_len(b) }
    proves { i <= result && result <= limit }
{
    if i < limit && (byte_at(b, i) == 32 || byte_at(b, i) == 9)
    {
        first(b, i + 1, limit)
    }
    else
    {
        i
    }
}
```

The compiler checks the receiver and cursor of every byte read. The
left operand of `&&` must establish `i < limit` before any read. This
also ensures `i + 1` fits the signed index and preserves the guard.
The next call must keep the same input and limit and move by exactly
one. The distance to the limit then decreases. The stopping branch
must return the current cursor. The test can be equality to a byte
literal or a disjunction of those equalities.

For independent replay use the collection key `Bytes`. At distance
`n = limit - i`, the possible offsets have a type with `n + 1`
positions. The kernel builds the family by natural elimination.

```text
Position 0       = Eq Nat 0 0
Position (n + 1) = (Eq Nat 0 0) + Position n
scan             : (n : Nat) → Vec Bool n → Position n
```

Here `+` denotes a disjoint sum. The empty window has one endpoint.
A false decision stops in the left branch. A true decision advances,
wrapping the recursively obtained endpoint in the right branch.
Vector elimination checks this for an arbitrary sequence of decisions.
Decisions occur in scan order. The number of right injections gives
the offset from the initial cursor.

The source guard, arithmetic correspondence and abstraction of byte
tests as arbitrary decisions are trusted. The receipt binds the
ordered tested literals so a changed predicate requires a new receipt.
The theorem establishes the bounds. The stopping byte remains an
execution property. No general source `Fin` declaration, stack bound
or arbitrary recursion rule is provided.

### Scanning to the earlier of two limits

The compiler's [escape reader](../../compiler/interfaces/literals.rs.wvl)
calls `asciiEnd(src, i, i + 10)`. Its requested end can exceed the
buffer length. The checked helper therefore bounds the starting cursor
against both ends independently.

```rust
fn asciiEnd(src: Bytes, i: Int, limit: Int) -> Int
    requires { 0 <= i && i <= limit && i <= byte_len(src) }
    proves { i <= result && result <= limit && result <= byte_len(src) }
{
    if i >= limit || i >= byte_len(src) || byte_at(src, i) > 127
    {
        i
    }
    else
    {
        asciiEnd(src, i + 1, limit)
    }
}
```

The compiler checks that both bounds precede the byte read. The
recursive branch is reachable only below both limits. Advancing by
one therefore preserves both inequalities without signed overflow.
The stopping threshold must be a byte literal.

Replay binds two arbitrary naturals, `r = limit - i` and
`b = byte_len(src) - i`. A kernel term computes their minimum by
natural elimination, returning zero if either input is zero and
consuming one successor from each otherwise. The previous endpoint
proof is applied to the resulting length.

```text
(r : Nat) → (b : Nat) → Vec Bool (min r b) → Position (min r b)
```

The trusted translation relates the signed source guard to these
two distances. It abstracts the threshold test to a sequence of
decisions, binding the tested literal to the receipt. The theorem
covers the helper with its stated guard. The caller needs a separate
argument for the safety of the addition.

### Reserving a signed escape window

The [literal decoder](../../compiler/interfaces/literals.rs.wvl)
now uses a private `escapeWindow` function for its original endpoint
calculation and byte slice. The isolated proof adds these clauses to
the unchanged helper.

```rust
fn escapeWindow(src: Bytes, i: Int) -> Bytes
    requires {
        0 <= i && i <= byte_len(src) && i <= 9223372036854775807 - 10
    }
    proves {
        byte_len(result) <= 10 && byte_len(result) <= byte_len(src) - i
    }
{
    let end = asciiEnd(src, i, i + 10);
    byte_slice(src, i, end)
}
```

The checker requires the exact signed maximum and a fixed width in
the range 0 through 64. The subtraction in the guard reserves the
width before addition. Both the requested cursor and input bounds
must refer to this same slice. The checker reexamines the local
two-limit scanner and its proof. A missing proof, a substituted
implementation or an unrelated end variable cannot supply the bound.

Replay checks two terms. Given a nonnegative cursor and arbitrary
remaining slack, adding the actual offset and then the slack must
produce the same natural as reserving the guard width and adding the
same slack. The source guard justifies treating
`Int.max − cursor − reserved` as nonnegative. Kernel conversion
checks the reconstructed sum using the declared and actual widths
separately. Replay also specializes the local scanner proof to the
requested width. Given `available = byte_len(src) - i`, the expected
index is `Position(min(bound, available))`, with `bound` read from the
postcondition. The proof binds the scanner predicate to the caller
receipt. It assumes that the returned slice has length `end - i`.

The bounds permit an empty result. In the decoder, `readScalar` calls
`escaped` when the current byte is 92 (backslash). A second contract
on the same helper proves a nonempty result for this case.

```rust
    requires {
        0 <= i && i < byte_len(src) && i <= 9223372036854775807 - 10
            && byte_at(src, i) == 92
    }
    proves {
        byte_len(result) <= 10 && byte_len(result) <= byte_len(src) - i
            && 1 <= byte_len(result)
    }
```

The first read follows both index checks. The request must be positive
and the first byte must pass the actual scanner cutoff, at most 127.
Replay computes the decision from both literals and includes them in
the receipt identity. For any remaining request `r`, remaining input
length `b` and decision vector `xs` of length `min(r, b)`, it checks

```text
scan(r+1, b+1, decision :: xs) = inr(scan(r, b, xs))
```

The right injection records an advance. A rejected byte reduces the
left side to the other injection, so reflexivity fails. In particular,
a one-byte input starting at zero yields a slice of length one.

### Padding the bounded ASCII prefix

The decoder reads scalar 1 of the prefix, so a lone backslash requires
a sentinel. The private helper below starts at zero in the actual call
`paddedOctets(escapeWindow(src, i), 0)`. The checked version uses the
same signature and body.

```rust
fn paddedOctets(src: Bytes, i: Int) -> Text
    requires { 0 <= i && i <= byte_len(src) && byte_len(src) <= 10 }
    proves { text_len(result) == byte_len(src) - i + 1 }
{
    if i >= byte_len(src)
    {
        " "
    }
    else
    {
        text_concat(
            char_text(char_of(byte_at(src, i))),
            paddedOctets(src, i + 1)
        )
    }
}
```

The comparison establishes either the exact end or a safe read and
increment. Each octet lies between 0 and 255, entirely below the
surrogate interval, and supplies one scalar. The prefix scanner stops
before any octet above 127. On that restricted input each scalar
matches its single-byte UTF-8 spelling. The general UTF-8 decoder
still handles multibyte source text elsewhere. This helper would
map an arbitrary high octet directly to its numeric code point.

Replay models an octet as a vector of eight bits. Induction on
`n = byte_len(src) - i` produces a vector of length `n + 1`. The
empty suffix yields the single code 32. Each step retains the head
and prepends it to the padded tail. The checker bounds input length by
a literal between 0 and 64 to prevent signed overflow in the result
length. The receipt records this bound, so a stricter precondition
requires fresh evidence.

### Discharging the decoder's two helper guards

The [preparation test](../../tests/verify/prepared.sh) takes the nested
call directly from `escaped` and checks the expression in a closed
module with both helpers and the scanner. The call site has a new
proof obligation.

```rust
fn prepared(src: Bytes, i: Int) -> Text
    requires {
        0 <= i && i < byte_len(src) && i <= 9223372036854775807 - 10
            && byte_at(src, i) == 92
    }
    proves { 2 <= text_len(result) }
{
    paddedOctets(escapeWindow(src, i), 0)
}
```

Both checks resolve the exact local declarations and recheck the
bodies. The caller's byte premise and reserve must match the window.
The input and cursor must be unchanged, and the padding call must
start at zero. The window guarantees between one and ten octets, so
its maximum must fit the capacity in the actual padding declaration.
A larger capacity works, but changes the receipt.

Replay keeps the strict scan evidence and specializes the padding
proof to vectors of length `n + 1` for arbitrary `n`. The result
index is `n + 2`, so scalar 1 exists. The source checks connect the
two derivations using the byte, width and receiver constraints. The
kernel checks the reconstructed terms. This assumes the mapping of
source tests to decisions and primitive operations on slices, octets,
characters and text. It does not verify host UTF-8 decoding, establish
the outer decoder's precondition on every parser path, or cover later
escape processing. The shipped bootstrap sources use the same helper
bodies without proof clauses. Tests add clauses in closed modules so
beta.12 can still rebuild the compiler.

### Classifying signed byte reads

A caller can pass the sentinel from `Octets.at` directly to a
classifier. The following postcondition holds on the entire signed
domain, including negative arguments and integers larger than a byte.

```rust
fn digit(b: Int) -> Bool
    proves { result == (b > 47 && b < 58) }
{
    b >= 48 && b <= 57
}
```

Both expressions must consist of comparisons between the sole input
on the left and an integer literal from 1 through 254 on the right,
joined with `&&` and `||`. For each allowed comparison every input
below zero has the same truth value as zero. The corresponding upper
representative is 255. This equivalence extends through both Boolean
connectives. The ordinary checker therefore exhausts the 256 classes
within the original case budget. A comparison with zero or 255, an
arithmetic operand or a hidden unsupported arm prevents this reduction.

`BooleanEvidence` separately translates the implementation and claim
into closed functions of eight Boolean arguments, most significant bit
first. It merges identical constant branches. The kernel checks
reflexivity against equality of the two functions by conversion.
The signed reduction and the translation of comparisons to decision
trees remain trusted. The receipt binds the module, function and
both canonical truth tables. Equivalent spellings can share evidence.
This rule adds no precondition to the caller and admits no other
unbounded arithmetic.

### Contracts on shipped encoding and I/O functions

Eighteen functions carry their contracts in the library itself.
The normal project builds check them before running the callers.

| Function | Checked result | Public use |
| --- | --- | --- |
| [ByteView.window](../../stdlib/encoding/byte_view.rs.wvl) | Preserve the buffer, relative offset and requested length on an available range, otherwise mark the result invalid | Byte subranges in binary decoders |
| [ByteView.continuation](../../stdlib/encoding/byte_view.rs.wvl) | 128 through 191 inclusive | The second byte of a two-byte UTF-8 sequence |
| [ByteView.appendByte](../../stdlib/encoding/byte_view.rs.wvl) | A 55-bit prefix and one octet fit in a nonnegative signed word | Both byte orders and both signs |
| [ByteView.appendPayload](../../stdlib/encoding/byte_view.rs.wvl) | A 15-bit prefix and six bits fit in 21 bits | UTF-8 continuation bytes |
| [ByteView.restoreSign](../../stdlib/encoding/byte_view.rs.wvl) | The correct sign and inverse across the whole nonnegative range | Signed words including the machine minimum |
| [BinaryHex.encodedLen](../../stdlib/encoding/binary_hex.rs.wvl) | Double the length when representable, otherwise −1 | Hexadecimal output planning |
| [BinaryHex.decodedLen](../../stdlib/encoding/binary_hex.rs.wvl) | Count complete pairs of hexadecimal digits, or return −1 for a negative length | Planning the decoded byte count |
| [BinaryHex.digit](../../stdlib/encoding/binary_hex.rs.wvl) | Read the hexadecimal digit at an in-range index or return −1 | Both nibbles emitted by the encoder |
| [BinaryHex.nibble](../../stdlib/encoding/binary_hex.rs.wvl) | Both letter cases and decimal digits decode to 0 through 15. Every other signed input gives −1 | Hexadecimal parsing |
| [BinaryHex.invalidDigit](../../stdlib/encoding/binary_hex.rs.wvl) | The decoder returns a negative value exactly outside the three hexadecimal digit ranges | Reporting the first malformed input byte |
| [Bufio.prefixLast](../../stdlib/io/bufio.rs.wvl) | Read the final byte of a nonempty input prefix | Removing a carriage return before a line feed |
| [Bufio.dropCR](../../stdlib/io/bufio.rs.wvl) | The guarded prefix read is safe. Remove one byte on a trailing carriage return, otherwise preserve length | Final step of splitting lines |
| [Shapefile.order](../../stdlib/encoding/shapefile.rs.wvl) | Negative signed bits map to a nonpositive key whose sum with the input is the machine minimum. Other bits are preserved | Polygon closure and geographic bounds |
| [JsonStream.digit](../../stdlib/encoding/json_stream.rs.wvl) | 48 through 57 inclusive | A one-byte JSON number |
| [JsonStream.hex](../../stdlib/encoding/json_stream.rs.wvl) | Hexadecimal digit 0 through 15, or −1 | Each digit of a JSON Unicode escape |
| [JsonStream.appendHex](../../stdlib/encoding/json_stream.rs.wvl) | Twelve bits followed by four bits fit in one UTF-16 unit | Default hexadecimal fold |
| [JsonStream.pairCode](../../stdlib/encoding/json_stream.rs.wvl) | A guarded pair yields U+10000 through U+10FFFF | JSON surrogate decoding |
| [Archive.safe](../../stdlib/encoding/archive.rs.wvl) | ASCII digits and letters, hyphen, dot and underscore | An octet within a ZIP member segment |

Use a matching compiler and library. Beta.12 can bootstrap the new
compiler, but cannot itself check all eighteen proofs.
The parser, number grammar and complete path policy remain outside
these claims. In particular, the archive reader treats slash as
a separator before it calls `safe`.

```sh
wvl project . json
wvl project . zip
wvl project . shapes
bash tests/verify/encoding.sh wvl
```

### Signed input to a small digit

[JsonStream.hex](../../stdlib/encoding/json_stream.rs.wvl) computes an
integer, so simply recognizing the valid bytes would miss a wrong
subtraction. Its contract specifies the exact result, using open
intervals and a different order for the two alphabetic ranges.

```rust
fn hex(b: Int) -> Int
    proves {
        result == (if b > 47 && b < 58 { b - 48 }
            else { if b > 96 && b < 103 { b - 87 }
                else { if b > 64 && b < 71 { b - 55 } else { -1 } } })
    }
{
    if b >= 48 && b <= 57 { b - 48 }
    else { if b >= 65 && b <= 70 { b - 55 }
        else { if b >= 97 && b <= 102 { b - 87 } else { -1 } } }
}
```

Both sides must be chains of at most sixteen interval tests on the
single input. Each arm uses a nonempty interval with lower and upper
comparisons to literals from 1 through 254. A branch can return a
literal from −1 to 15, or subtract a nonnegative constant from the
input when both endpoints prove a result from 0 through 15. The
final fallback must be a literal. Thus inputs below zero and above
255 choose the same fallback as the two endpoint representatives.
An unguarded subtraction on those tails could overflow even if the
two expressions agreed for all byte values.

The compiler checks both expression trees before evaluating the
representatives. Independent replay turns each result into a natural
number. Zero represents the −1 sentinel and the successor of each
digit represents that digit. This encoding distinguishes failure
from a valid zero digit. Kernel conversion compares the two closed
functions of eight Boolean inputs. The natural encoding and the
reduction of signed inputs to byte representatives are part of the
source translation. This rule does not prove general arithmetic,
UTF-16 pair construction or the entire JSON reader.

### Checking the decoder at the call site

The scanner checks each candidate with `BinaryHex.invalidDigit`. Its
claim is about the signed input, including values outside a byte.

```rust
fn invalidDigit(b: Int) -> Bool
    proves {
        result == ((b < 48 || b > 57) && (b < 65 || b > 70)
            && (b < 97 || b > 102))
    }
{
    nibble(b) < 0
}
```

The call must pass its only parameter unchanged to a local checked
digit classifier with no precondition or effect. Both declarations
use the same 256 representatives, including both signed tails.
The compiler checks the callee and then evaluates the caller's
claim at each representative. The declared ranges must use the
same class of comparisons to literals from 1 through 254.

Independent replay builds two functions with nine Boolean inputs.
One input selects either the decoded digit or its sign. The other
eight select the byte. For the sign projection the kernel's natural
number eliminator maps a successor to one and the failure sentinel
to zero. The expected projection comes from the caller's range
tests. The digit projection keeps the callee's actual and claimed
outputs in the checked equality, so replacing a digit with a
different valid digit still changes the required evidence.

The [caller tests](../../tests/verify/nibble.sh) exercise the real
scanner on all 65,536 two-byte windows, check a separate octal
reader and distinguish stale evidence from a changed classifier.
Only the digit and sign claims are proved. Offsets, complete scans
and output-buffer behavior remain runtime checks.

### Bounded hexadecimal accumulation

The default JSON decoder multiplies the prefix by sixteen and adds
the next digit. Its last step can start with at most three digits.

```rust
fn appendHex(v: Int, digit: Int) -> Int
    requires { (0 <= v && v <= 4095) && (0 <= digit && digit <= 15) }
    proves { 0 <= result && result <= 65535 }
{
    v * 16 + digit
}
```

The extra rule recognizes this specific shape for two distinct
integer parameters. Both inclusive ranges start at zero. The high
and low maxima must be decimal literals of the form `2^h - 1` and
`2^k - 1` with positive widths. The literal multiplier is `2^k`.
For an accepted composition the output range ends at `2^(h+k) - 1`
and the total width is at most 63. The ordinary small finite checker
keeps its existing budget.

Multiplication by a positive number and addition are monotone here.
The compiler checks the maximum corner against the signed ceiling by
division before computing the product and sum. The corner also gives
a concrete counterexample for an undersized output bound.

Independent replay matches the decimal spellings against masks,
interprets the two inputs as little-endian vectors of Boolean bits,
and prepends the low bits to the high bits by vector elimination.
The kernel checks that this witness has the promised output length.
The source translation connects multiplication and addition with
concatenation for these exact unsigned fields. Integer representation
and the target arithmetic implementation remain trusted.

The guarantee is local to the default step under its precondition.
It does not establish the invariant at every recursive call of
`hex4` or place a contract on the custom `HexStep` supplied to
`startWith` or `nextWith`. The tests exercise a deliberately
different callback.

### Translated fields and surrogate pairs

A JSON high surrogate occupies 55296 through 56319. A low surrogate
occupies 56320 through 57343. After subtracting their respective
bases, both inputs fit ten bits. The same radix check then applies.

```rust
fn pairCode(high: Int, low: Int) -> Int
    requires {
        (55296 <= high && high <= 56319) && (56320 <= low && low <= 57343)
    }
    proves { 65536 <= result && result <= 1114111 }
{
    (high - 55296) * 1024 + (low - 56320) + 65536
}
```

The translated form permits positive interval endpoints up to 21 bits.
The checker requires exact base subtractions and a final addition of
the output base. It subtracts that base from the available signed
headroom before checking the product and sum. The unshifted form
retains its 63-bit ceiling.

Independent replay constructs a conjunction using a polymorphic
function that supplies four proofs to its consumer. Three equalities
compare the literal offsets with their declared bases as 21-bit
vectors. Each must type-check by reflexivity. The fourth component
is the original composition proof on normalized inputs. The source
translation interprets these interval coordinates and their widths.
A coherent move to a different origin with unchanged widths can pass
on its own but cannot reuse the original receipt.

The live caller `unicode` excludes isolated low surrogates and `pair`
checks the second escape before invoking this helper. These guards
remain checked at runtime. The proof checks the arithmetic assuming
the two guards, and does not prove the enclosing parser or any
user-supplied decoder callback. The public tests check 2,048 pairs
across the two diagonals, six malformed sequences and two mutations
that admit an out-of-range argument. A separate test exports the
private body in scratch and compares every permitted pair against
JavaScript's `String.fromCharCode(h,l).codePointAt(0)`.

### Signed word accumulation

The [word reader](../../stdlib/encoding/byte_view.rs.wvl) folds bytes
from the most significant end in either byte order. It now uses the
same radix proof with a 55-bit prefix and 8-bit digit. Unsigned
64-bit reads still return two 32-bit halves. The proof checks the
nonnegative step through 9,223,372,036,854,775,807.

The signed reader inspects the first byte and complements every
octet of a negative word before the checked step. At the end it
restores the sign with `-1 - acc`. The greatest nonnegative prefix
therefore yields the most negative signed integer without ever
forming its positive magnitude.

The internal reader requires a valid window for the full word and
permits eight bytes only for signed reads. It validates the range at
entry and passes backing byte offsets to the loop. Each step checks
its prefix and byte. The signed conversion now proves its inverse.
The recursive offset, sign-selection and length invariants remain
outside the static proof.

The [byte order tests](../../tests/verify/words.sh) read all 65,536
half words, both signed endpoints and every octet value at every
position in longer words against zero and all-one backgrounds.
The tests check both byte orders against JavaScript DataView
encodings. Three mutations change an octet complement, omit the
window check and break the final sign restoration. Each must trip
a precondition or postcondition. The last mutation demotes the proof
to a runtime assertion in scratch to exercise that failure separately.

### Signed affine arithmetic

The [affine checker](../../compiler/verify/affine.rs.wvl) handles a
signed input with an optional Boolean parameter. It supports a
single interval guard or combinations of literal tests, and a single
conditional at the top of the body or claim. Each arm may compute
with signed constants, addition, subtraction, negation and products
by literal coefficients. The claim can compare the result with
other affine expressions in the input and result. Comparisons admit
equality and ordered inequalities, combined by conjunction. A
disequality can be used in a branch guard, but endpoints cannot
establish a general disequality across an interval.

```rust
fn restoreSign(acc: Int, negative: Bool) -> Int
    requires { acc >= 0 }
    proves {
        if negative { result <= -1 && -1 - result == acc }
        else { 0 <= result && result == acc }
    }
{
    if negative { -1 - acc } else { acc }
}
```

At the largest positive input the negative branch returns the
machine minimum. This is also how the reader reaches the most
negative signed word. A second consumer,
[BinaryHex.encodedLen](../../stdlib/encoding/binary_hex.rs.wvl),
returns −1 for a negative length or one above 4,611,686,018,427,387,903.
The checked doubling branch stays between zero and
9,223,372,036,854,775,806 and equals the sum of two copies of the
input.

The third consumer, [Shapefile.order](../../stdlib/encoding/shapefile.rs.wvl),
converts signed containers for binary64 coordinates to comparison
keys. Negative zero has just the sign bit set. Its key must sum with
the machine minimum to that same minimum, so its key is zero. The
positive zero key is zero by identity. The gate changes one endpoint
of a real polygon ring to negative zero, then to the smallest positive
subnormal. Only the first change preserves closure. The arithmetic
contract alone does not verify binary64 decoding or polygon validity.

**Why endpoint checks suffice.** Each comparison in a guard
compares the input with a signed literal, or tests the Boolean
parameter. The compiler visits the two machine limits and each
literal with its representable immediate neighbours, for both flag
values when present. These include the endpoints of every interval
with constant guard decisions. Within one such interval every
intermediate arithmetic expression is affine. An affine expression
takes its extrema at the endpoints, and so does the mathematical
difference of two affine expressions. The compiler checks each
operation for signed overflow before evaluating it and compares
operands directly. An empty domain fails. The compiler limits the
list to 32 points, including repeated guard literals. These checks
leave the ordinary 256-case exhaustive checker unchanged.

**Independent evidence.** The
[second elaborator](../../compiler/kernel/affine.rs.wvl) constructs
disjoint intervals and singleton cells at guard thresholds. It
supports up to ten comparisons against literals across the guards.
It uses a separate magnitude representation with a 31-bit low limb
to evaluate every selected intermediate, including the absolute
magnitude of the machine minimum. A high product beyond the signed
domain is rejected before the limb multiplication. The generated
closed proposition compares signed words by flipping the sign bit
and comparing the remaining bits in unsigned order. The kernel
reduces Boolean eliminators for endpoint comparisons, result bounds
and the signed domain partition. It checks that the first and last
limits match the machine endpoints, each cell is ordered and each
successive start follows the previous end by one. A carry can cross
from −1 to zero but cannot wrap from the maximum to the minimum.
Every distinct guard cut must appear as a singleton. These checks
cover even the cells that fail the precondition.

The [partition controls](../../tests/verify/partition.rs.wvl) inject
eight broken interval lists before building the proposition. They
require a kernel type error for gaps, overlaps, a missing singleton
and a reversed interval. An exhausted budget would fail the test.

**Guard selection.** Once all thresholds are isolated, each comparison
has a constant result on its cell. For each Boolean flag value the
translator proposes a child index using the left endpoint. The same
index picks a syntax child and determines which outcome the kernel
must verify. A false precondition still contributes a proof of
exclusion. Body and claim guards with identical syntax share the
index and its proof. Other guards have separate checks. The kernel
reduces signed comparisons and Boolean combinations independently
of the translator's proposed index. It also checks the selected
arithmetic at both endpoints, or once for a singleton.

The [affine gate](../../tests/verify/affine.sh) changes decisions
about zero or inverts the Boolean parameter in a scratch selector.
Seven declarations have arithmetic that would pass for either
decision. Each has to pass before the change and fail with a kernel
type error afterwards. Cases include admitting and excluding zero,
a reversed comparison, compound conditions and shared guards.

**Intermediate arithmetic.** Each selected addition, subtraction and
nonliteral negation has an exact signed result certificate. The
kernel verifies the proposed result bit by bit from the low end.
At a pair of equal input bits, the result bit equals the incoming
carry and the next carry equals the common input bit. At unequal
input bits the result bit flips the incoming carry and the carry
itself continues. Subtraction complements the second operand and
starts with a carry of one. At the sign bit the incoming and outgoing
carry must match. This rejects signed overflow even if the proposed
word is the correct wrapped result.

The [test harness](../../tests/verify/partition.rs.wvl) changes a
limb result from four to five in a scratch evaluator. Both results
would pass the positive-range postcondition. The exact certificate
must still reject the altered addition and subtraction.

A second calculation of each product expands the smaller absolute
factor from high to low. For a nonzero result in range that factor
has at most 32 bits. This avoids a long chain for cases such as
multiplication of the signed minimum by one. A negative multiplier
first reverses the sign of the multiplicand with checked subtraction.
The kernel verifies each proposed doubling by comparing the shifted
bits, requiring a zero low bit and preserving the original sign.
It checks each subsequent addition with the same carry proof as
ordinary addition. The last step checks the offered product bits
directly. Zero and unit factors reduce to word equalities.

The [direct controls](../../tests/verify/partition.rs.wvl) include
dense 31-bit factors, both sides of the positive square limit,
wrapped answers, and altered intermediate shifts and additions.
In a scratch evaluator the first doubling of four becomes nine,
and the first partial sum of three copies of seven becomes 22.
Replaying even the corresponding false answers of 18 and 51 must
produce kernel type errors. A fuel error fails the test.
A closed Boolean claim uses reflexivity on true to avoid copying
the large term into the proof. Conversion checks the complete claim.

The trusted source translation still includes recognizing the affine
fragment, extracting guard syntax, associating a syntax child with
its proposition, deriving whole-interval facts from endpoints,
choosing the multiplier and decomposing it into binary digits
and translating numeric inputs and literals into bits. The kernel
checks the resulting concrete proposition. The endpoint theorem and
the backend's integer implementation remain outside the proof.
Unsupported declarations may use an existing proof fragment or fail.
Exhausting replay fuel always fails.

```sh
wvl verify --entry ByteView.restoreSign stdlib/encoding/byte_view.rs.wvl
wvl verify --entry Shapefile.order stdlib/encoding/shapefile.rs.wvl
wvl verify --entry BinaryHex.encodedLen stdlib/encoding/binary_hex.rs.wvl
wvl verify --entry BinaryHex.decodedLen stdlib/encoding/binary_hex.rs.wvl
wvl verify --entry BinaryHex.digit stdlib/encoding/binary_hex.rs.wvl
wvl verify --entry Bufio.prefixLast stdlib/io/bufio.rs.wvl
wvl verify --entry Bufio.dropCR stdlib/io/bufio.rs.wvl
bash tests/verify/trim.sh wvl
bash tests/verify/affine.sh wvl
bash tests/verify/affine.sh wvl --oracle
```

The [affine gate](../../tests/verify/affine.sh) also checks large
negative coefficients, intermediate overflow followed by algebraic
cancellation, false claims at interior branch points, a moved guard
and separate compiler and replay failures. The optional
[Python oracle](../../tests/verify/arithmetic_oracle.py) compares 680
signed operations with arbitrary-precision results. Its 480 sums
and differences exercise both the overflow check and the exact
certificate. Its 200 products exercise the shift-and-add check.
A fixed seed covers overflow boundaries and interior values. The default
gate and production checker run without Python.

### A decoded length with a discarded low bit

[BinaryHex.decodedLen](../../stdlib/encoding/binary_hex.rs.wvl) counts
complete hexadecimal digit pairs. The [quotient tests](../../tests/verify/quotient.sh)
check the following claim in the complete library file with
`wvl verify --entry BinaryHex.decodedLen`. The original executable
expression stays unchanged. A build with runtime contracts checks
the new length condition after computing the result.

```rust
fn decodedLen(n: Int) -> Int
    proves {
        if n < 0 { result == -1 }
        else { 0 <= result && result * 2 <= n && n <= result * 2 + 1 }
    }
{
    if n < 0 { -1 } else { n / 2 }
}
```

The compiler recognizes a single Int parameter. The body and claim
both split at `n < 0`. The negative branch remains affine. The
nonnegative branch divides the parameter by a power of two from
2 through 256. Its claim may compare affine expressions in the
parameter and result. Every intermediate operation must fit.

Write the nonnegative input as `d*q+r`, where `d` is the divisor.
The entire signed nonnegative domain has a final complete block
because `d` divides the mathematical value `MAX+1`. The quotient
therefore ranges from zero to `MAX/d` and the remainder from zero
to `d-1`, independently. Substitution makes every admitted expression
affine in these two coordinates. Their four corner pairs suffice for
the comparisons and for the extrema of each intermediate value.
Checking only zero and `MAX` would miss the largest even input.

Independent replay checks the proposed upper quotient, last block
start and remainder mask using exact multiplication and addition.
In particular `d*qMax + mask` must equal `MAX`, and `mask = d-1`.
The kernel checks the selected guard results, the negative interval
endpoints and the arithmetic and comparisons at each corner.
The rectangular domain argument, affine recognition and the
meaning of division on nonnegative Ints are part of the source
translation. Signed division on negatives, arbitrary divisors and
claims containing division are outside the rule.

The gate replays the shipped declaration against all seven views.
It converts the complete module with its ByteView dependency and
compares the compiled JavaScript byte for byte. Each supported
divisor is tested against a right shift for nonnegative inputs
and the sentinel for negative inputs at both signed limits and
nearby values. It also rejects twelve changed programs and an obsolete
receipt. Four altered claims each fail at exactly one corner,
including separate failures at one and at the largest even input.
The [partition checks](../../tests/verify/partition.rs.wvl) pass
altered quotient, product and mask values directly to the kernel.
Replay including receipt comparisons used 228,025 steps for division
by two and 426,597 for division by 256 in the same postcondition,
within the existing 500,000 step limit.

```sh
bash tests/verify/quotient.sh wvl
```

### Affine indices into immutable byte tables

[BinaryHex.digit](../../stdlib/encoding/binary_hex.rs.wvl) reads one
byte from the hexadecimal alphabet after rejecting negative indices
and values above 15. The checker accepts other functions using the
same principle. The following example chooses the odd positions.

```rust
fn code(x: Int) -> Int
    requires { x >= 0 && x <= 3 }
    proves { result == byte_at(b"a1b2c3d4", 2*x + 1) }
{
    byte_at(b"a1b2c3d4", 2*x + 1)
}
```

The selected body must be a primitive read. Its selected claim
must equate the result to the same read. Each arm may also use
the existing scalar rules. The index must be a signed affine
expression in the input. For each permitted cell, the compiler
and the independent elaborator check that the index calculation
does not overflow and that it stays between zero and the table
length minus one. A decreasing index is fine. Under these conditions
the two reads of an immutable table are equal. The byte values
themselves need not increase or decrease with the index.

Both translations require the same index syntax, a raw printable
ASCII table of 1 through 64 bytes and an unshadowed primitive.
Escapes are excluded since printed width may differ from byte length.
The kernel checks all seven bits of every character, including bytes
that are never read at a cell endpoint. Changing a middle byte in both
the body and claim produces a valid new proof but an old receipt
fails replay. The gate also checks a shadowing function, local
parameter, imported name and generated struct accessor. A module
with unsupported declaration kinds cannot use this rule.

This fragment trusts primitive lookup semantics and the connection
between source syntax and the generated proposition. It does not
supply general dependent function types, arbitrary table decoding,
or an inference rule for the contents of a dynamically supplied
collection.

### A read bounded by a dynamic prefix length

[Bufio.dropCR](../../stdlib/io/bufio.rs.wvl) passes a nonempty buffer
and its actual size to this private reader.

```rust
fn prefixLast(data: Bytes, n: Int) -> Int
    requires { n > 0 && n <= byte_len(data) }
    proves { result == byte_at(data, n - 1) }
{
    byte_at(data, n - 1)
}
```

The source rule accepts one or two immutable byte arguments followed
by a signed prefix length. The precondition must join a scalar guard
on that length with an upper bound by the selected buffer's length.
Both conjunct orders and both orientations of the upper comparison
are supported. The source checker verifies unique typed parameters,
the same buffer for the length and both reads, and identical affine
index syntax. An empty domain, an unsafe intermediate or an index
outside the prefix fails.

The independent elaborator resolves the three buffer references
to argument positions. The kernel checks agreement of those
positions and the affine obligations on each interval. For an
admitted length `n`, the index must be nonnegative and strictly below
`n`. The trusted translation uses the supplied premise
`n <= byte_len(data)` to extend that result to the full buffer.
Checking the smallest allowed buffer suffices because the index
depends only on `n`. The checker does not sample buffer contents.

The gate passes unequal buffers and an empty unused one, switches
the length owner independently of the reads, changes the returned
position, shadows the length primitive and introduces signed
overflow before cancellation. Two functions selecting different
parameters can each pass but cannot exchange receipts.

### Proving the caller's guard

[Bufio.dropCR](../../stdlib/io/bufio.rs.wvl) also carries a proof.
Its postcondition refers directly to the last byte. The implementation
calls the private reader only after a successful nonempty test. The
compiler resolves that function locally, rechecks its prefix contract
and requires the same buffer and its let-bound length as arguments.
The upper length bound holds by equality. The left operand of
short-circuit conjunction must imply the callee's lower bound. A
stronger precondition can preserve the callee's own proof while
invalidating its caller.

The kernel elaborator reconstructs the callee's complete proposition.
It links the two thresholds, the position inspected by the callee,
the expected byte and the number of bytes removed. Both successful
length extrema are checked for signed subtraction. The source
translation uses the semantics of short-circuit evaluation, immutable
byte reads and half-open slices. The conclusion concerns length.
The actual returned bytes are exercised separately in the
[trim gate](../../tests/verify/trim.sh), including a second function
that inspects the penultimate byte. Both run on all 65,793 byte arrays
of lengths zero through two.

The supported caller has one Bytes argument, one local length, and
a conditional whose successful branch takes a prefix. Its local
reader uses a single Bytes input and a literal backward offset.
Normalized positive thresholds and offsets fit in one byte.
The rule excludes imports and arbitrary effects. The call
precondition remains checked at runtime.
The [Bufio law gate](../../tests/library/check.sh) changes the
compared byte in both the implementation and its claim. This
keeps the altered declaration internally consistent so that the
independent carriage return law can catch the behavioral error.

### Returning a bounded byte window

[ByteView.window](../../stdlib/encoding/byte_view.rs.wvl) keeps the
original byte buffer. A successful call returns the requested number
of bytes at an offset relative to the input view. The empty window
at its end is legal. An invalid input view or request returns a
zero offset and the invalid length marker, −1.

The runtime contract checks the length and relative offset on success.
It checks that the request was unavailable on a marked result. This
avoids rescanning the guards on each successful call. The static
rule checks more. It inspects both constructors, both guard definitions
and the record layout. The checks of the lower and upper bounds must
precede each subtraction. A renamed record or helper can qualify.
Reordering the two integer fields without changing the constructor
arguments cannot.

Let `n` be the length of the backing bytes, `s` the view's start,
`l` its length, `p` the requested position and `k` the size.
On success the guard gives five nonnegative quantities whose sum
is `n`.

```text
s    p    k    l − k − p    n − s − l
```

Consequently `s + p` is representable and `k ≤ n − (s + p)`.
Independent replay resolves each argument, getter and local helper
again and checks signed additions, subtractions and comparisons
at the vertices of this region. The origin and the five cases with
one coordinate equal to the signed maximum suffice for these affine
expressions. The two unused lengths occur only through their sum,
so those two vertices share a calculation. The source recognizer,
the reduction to these vertices, the immutable byte length bound
and short-circuit evaluation remain trusted. The kernel checks
the resulting arithmetic. This rule does not prove arbitrary
record invariants, imported guards or backend byte representations.

The [window gate](../../tests/verify/subrange.sh) checks all seven
views and compares 13,122 runtime inputs with unbounded integer
arithmetic. They include invalid enclosing views, empty buffers,
zero-length requests and both signed limits. The
[partition gate](../../tests/verify/partition.rs.wvl) separately
offers incorrect offsets, remaining lengths and a wrapping sum
directly to the arithmetic checker.

```sh
wvl verify --entry ByteView.window stdlib/encoding/byte_view.rs.wvl
bash tests/verify/subrange.sh wvl
```

One local Node 26.8.1 measurement on macOS recorded 55.9 ms before
the contract and 78.0 ms after it per 100,000 valid windows of
512 bytes. Rechecking both availability and result validity took
132.8 ms. For 1,000 calls decoding 128 hexadecimal digits through
`HexProbe.payload`, medians were 391.7 ms before and 373.6 ms after.
The decoder samples overlapped. These are seven interleaved samples
after three warmups on a busy machine, with no speedup inferred.
The contract runs once per window, regardless of byte count.

### Checking a byte read without a per-byte assertion

The [octet gate](../../tests/verify/octet.sh) adds a proof to a temporary
copy of the complete [ByteView module](../../stdlib/encoding/byte_view.rs.wvl).
Removing exactly those lines must recover the original file byte for byte.
The shipped `octet` declaration has no proof annotation. Running the gate
checks its current body and helpers, and leaves the deployed code unchanged.

```rust
fn octet(v: View, i: Int) -> Int
    proves
    {
        if !valid(v) || i < 0 || i >= View_length(v)
        {
            result == -1
        }
        else
        {
            result == byte_at(View_bytes(v), View_start(v) + i) && 0 <= result
                && result <= 255
        }
    }
```

The body actually branches on `available(v, i, 1)`. The two checkers
inspect the definitions of both predicates. A nonnegative position
strictly below the view length requires at least one byte. Only then
does the last comparison in the helper use `length - 1`. The proof
links both reads to the same record's backing field and absolute
position. Changing both to read a different offset still fails, even
when the body and assertion agree.

For a successful call the backing length is the sum of the start,
position, one byte, remaining bytes in the view and remaining bytes
outside it. The four variable counts are nonnegative and total at most
the signed maximum minus one. Replay checks the origin and each of
the four maximal vertices. Arithmetic evidence includes the available
space after the start, the absolute read position, room for one byte
there and adjacency of the final index and view length. The reduction
to this region, the record operations and the primitive's immutable,
unsigned byte semantics remain trusted. Backend implementations are
tested separately. Arbitrary user accessors and imported guards do
not qualify for this rule.

```sh
bash tests/verify/octet.sh wvl
```

The gate compares 2,000 input tuples with an integer oracle for each
of the shipped and annotated modules. Examples include a declared
view longer than its backing even when the selected byte would be
physically readable, negative starts and both signed extremes.
It exercises all 256 byte values and rejects fifteen modified programs.
Three of those modified bodies also fail at runtime when the proof
is replaced with an assertion in scratch.

### UTF-8 continuation payloads

The [scalar reader](../../stdlib/encoding/byte_view.rs.wvl) checks the
width before folding continuation bytes. Removing the continuation
tag leaves a six-bit value. The most prefix bits available before the
last step are three from the first octet and six from each of two
continuations. The 15+6 proof applies the same radix rule and yields
a 21-bit bound. This alone would allow surrogate code points and
values above the Unicode maximum.

The caller checks its window and validates the result against the
canonical range for the declared length at runtime. This includes
surrogate exclusion. The [scalar tests](../../tests/verify/utf8.sh)
compare all 1,112,064 Unicode scalars with a web TextEncoder. The
malformed cases compare the first scalar with a fatal streaming
decoder because later trailing bytes are outside this read. Mutations
to the payload adjustment, overlong guard, surrogate guard and upper
limit each trigger a failed contract.

### Operator pairs and comment markers

The [parser](../../compiler/parser/reader.rs.wvl) and
[scanner](../../compiler/scanner/lex.rs.wvl) also use two bytes
together and, for a comment, the numeric spelling style. The
[formatter](../../stdlib/compiler/tokens.rs.wvl) shares the operator
classifier. Their standard library predicates use literal equality.
A two or three parameter classifier may use `==` or `!=` with an Int
parameter on the left and an integer from 1 through 254 on the right.
Conjunction and disjunction may group these tests in any order.
For example a checked extraction of the operator function reads

```rust
fn op_pair(a: Int, b: Int) -> Bool
    proves {
        result == ((b == 62 && (a == 45 || a == 124))
            || (b == 61 && (a == 61 || a == 33 || a == 60 || a == 62))
            || (a == 38 && b == 38) || (a == 124 && b == 124))
    }
{
    (a == 45 && b == 62)
        || ((a == 61 || a == 33 || a == 60 || a == 62) && b == 61)
        || (a == 38 && b == 38) || (a == 124 && (b == 124 || b == 62))
}
```

For each argument the compiler collects distinct literals from both
sides and adds zero as the representative for all other values.
Equality with any mentioned literal is constant across that last
class. The product therefore covers the entire signed domain. It must
fit the same 256-case budget. The actual operator function needs
8 × 5 = 40 cases. The comment function needs 8 × 5 × 3 = 120.

Independent replay assigns eight Boolean binders per parameter in
declaration order. It encodes each literal test as eight bit decisions,
merges trees in descending variable order and removes redundant choices
with identical branches. A separate source size check limits admission.
The kernel checks equality of the resulting closed functions. The
trusted translation includes the encoding, branch merging and removal
of redundant choices. The rule excludes ordering comparisons, calls,
arithmetic and direct equality between two parameters.

## Preserving a guarded input read

The [preserve example](../../tests/verify/vector_values.rs.wvl) appends
two values and states that every legal input index keeps its old value.
The guard remains a caller obligation, checked at runtime.

```rust
fn preserve(xs: Items, i: Int, x: Text, y: Text) -> Items
    requires { i >= 0 && i < Items_len(xs) }
    proves {
        Items_len(result) == Items_len(xs) + 2
            && Items_get(result, i) == Items_get(xs, i)
    }
{
    let added = Items_push(xs, x);
    Items_push(added, y)
}
```

The ordinary checker requires both interval bounds, one integer
parameter for the index and the same index in both lookups. It also
accepts the equivalent guard `Items_len(xs) > i && 0 <= i`.
The guard has a witness at zero on a singleton input. Unsupported
filters and weakened bounds fail. The index is reserved for the guard and reads. Every valid
result path must retain the guarded source as its original prefix.
Using a different vector with the same runtime length is insufficient.

## Checking an immutable update

With the same interval guard, a single update keeps the vector length
and a read at the guarded index returns the replacement. The
[replacement fixture](../../tests/verify/vector_values.rs.wvl)
includes a second value parameter so the negative control can write
a value of the right type to the right place and still fail the proof.

```rust
fn replace(xs: Items, i: Int, x: Text, y: Text) -> Items
    requires { i >= 0 && i < Items_len(xs) }
    proves {
        Items_len(result) == Items_len(xs)
            && Items_get(result, i) == x
    }
{
    Items_set(xs, i, x)
}
```

The ordinary checker records the last write at the guarded position.
Pushing other values leaves that information intact. Branches that
disagree lose the value evidence. Even a write on only one branch
prevents the checker from assuming that the original read is unchanged.

## Preserving a different position

The [two-index example](../../tests/verify/vector_distinct.rs.wvl)
checks both directions of an update under an ordered guard.

```rust
fn before(xs: Items, i: Int, j: Int, x: Text) -> Items
    requires { i >= 0 && i < j && j < Items_len(xs) }
    proves {
        Items_len(result) == Items_len(xs)
            && Items_get(result, i) == Items_get(xs, i)
    }
{
    Items_set(xs, j, x)
}
```

The guard puts both positions in bounds and separates the read from
the write. It has a witness for every element type supported here.
Take a vector of length two, `i = 0` and `j = 1`. The reverse case
writes at `i` and preserves the read at `j`. Parameter order is free.
Both index variables must be distinct integer parameters. When their
relative order is unknown, bound both positions and require that they
differ. For example, use the following guard with the same body and
postcondition as `before`. This also covers the case where `i > j`.

```rust
requires {
    0 <= i && Items_len(xs) > i
        && j >= 0 && j < Items_len(xs)
        && i != j
}
```

The checker accepts reordered and regrouped conjunctions, either
direction of the comparisons and `!(j == i)` as a disequality. A
strict order propagates a lower bound to the larger index and an
upper bound to the smaller one. Disequality does neither. Each bound
must refer to the same vector. Contradictory orders, extra variables,
unsupported arithmetic and unknown filters fail.

The independent pass also checks the guard, the exact source being
updated, the two read operands and the single direct update.
Both indices are reserved for their index roles, including for
vectors of integers.

The [scalar version](../../tests/verify/other_index.rs.wvl) reads
immediately after the update and returns one element. For example,
this function accepts either order of the two positions.

```rust
fn after(j: Int, x: Text, xs: Items, i: Int) -> Text
    requires {
        0 <= i && i < Items_len(xs)
            && 0 <= j && j < Items_len(xs)
            && i != j
    }
    proves { Items_get(xs, j) == result }
{
    Items_get(Items_set(xs, i, x), j)
}
```

Reading from `i` instead of `j` can expose the new value, so this
change fails the proof. Removing the disequality permits the same
failure at equal indices. A bound on a different vector or on a
different integer parameter cannot establish either access.

## Independent replay

[VectorEvidence][evidence] separately reads a single rs source buffer,
selects a module, function and collection by name, and constructs
[dependent terms](../../compiler/kernel/term.rs.wvl). Run the ordinary
compiler first. Replay is optional and does not run during compilation.

Direct scalar replay requires one unambiguous entry. It checks for
collisions with explicitly imported names, local constructors,
matchers, accessors and collection operations. A declared type or
explicit import cannot replace the primitive Bool, Int or Bytes
names in this fragment. Import resolution and checking other
declarations remain the compiler's responsibility. The direct
kernel also rejects a universe whose successor level cannot fit
a signed word. The preceding level still has a representable sort.

For any of the seven Wavelet source views, use the optional
[vector](../../compiler/kernel/vector_views.rs.wvl) and
[Boolean](../../compiler/kernel/boolean_views.rs.wvl) adapters.
`certifyVector(src, view, owner, name, alias)` and
`recheckVector(receipt, src, view, owner, name, alias, fuel)` use
the [shared source reader](../../compiler/kernel/views.rs.wvl).
`certifyBoolean` and `recheckBoolean` omit the collection alias.
Supply a single UTF-8 module and its explicit view name. The reader
uses the compiler's own conversion and syntax-tree comparison for
`py`, `ml`, `ex`, `lisp`, `law` and `logo`. It resolves Logo arities
within this file. Unknown views, malformed UTF-8 and conversion errors
fail without trying another parser.

An rs receipt can be checked against the equivalent declaration in
another view and vice versa. The shared converter belongs to the
trusted source path. Replay independently reconstructs the terms and
checks the proof. The receipt identifies the elaborated declaration
across views, without binding it to a filename or presentation.

For the length clause in `extend`, the target is

```text
(n : Nat) → (xs : Vec Bool n) → (b : Bool) → Vec Bool (succ n)
```

The witness is the elaborated function body. Accumulators are represented
in reverse order, so a right push becomes a left cons. The three copy loops
read the separate input slice in processing order. Boolean branches
become dependent elimination. A local binding becomes an applied lambda
whose argument type contains the argument's inferred index.

For `checkedPush`, the target is an equality of the supplied bit and
the head of the reversed result. The checker first ascribes the result
to the length family in the source clause. Applying the vector
eliminator then requires that same vector at the successor of the
requested index. This makes the zero case unreachable. The kernel
reduces the cons case and checks reflexivity. A body producing the
wrong value cannot certify the claim just by returning the right size.

[The payload example](../../tests/verify/vector_values.rs.wvl) uses
`Vec<Text>`. For each supported non-Boolean element type, replay
quantifies over an abstract type `A` in the kernel universe `U0`.
Each pushed parameter denotes an arbitrary inhabitant of `A`. No
arithmetic, conversions or literal interpretation is needed for that
proof. The receipt identifies the concrete element type as well.
Replaying a receipt for `Vec<Int>` against `Vec<Text>` fails even when
both functions elaborate to the same abstract theorem.

Single-source replay accepts one local vector alias, exports and
functions, without imports. For copy proofs it also accepts one local
payload declaration, either a nullary enum or a record of scalar
fields. The replay checker rejects duplicate entries and collisions
between constructors or accessors and checked functions or vector
operations. The proof is parametric in the element type. No field
contents or tags enter the claim. For a scalar read the receipt
identifies the element result separately from a
vector result. The two can share identical equality terms when the
scalar is read back from a write. Their receipts cannot substitute
for one another. For straight-line vector results use
`len(result) == expression` and optionally a second conjunct
`get(result, index) == value`, in that order. Index expressions use
parameter lengths, literals or addition of a literal. Individual
literals have at most two decimal digits and are at most 64. The
kernel must establish equality by conversion. A branch over a variable
can block that reduction even if the ordinary checker proves the same
result in both arms.

The `keepFirst` example appends two independent bits and retrieves the
first. For an index `i` with `d` elements from that position to the end,
the elaborator tries `d` nested vector eliminators. The kernel must
check the original result at both the declared length and `i + d`.
This fails if `i` measures an unrelated vector, even when the constant
offsets fit. Replay supports distances from one through sixteen and
remains subject to the kernel budget.

For a guarded read, the independent pass checks the source bounds and
identities itself. It inserts a natural argument for the nonnegative
index and proves a stronger prefix property, for all lengths. In the
reversed representation it deletes up to sixteen new cells by repeated
tail operations. The result must reduce to the original vector.
Each tail is an application of the existing dependent vector eliminator
with a predecessor index built by natural number elimination. Equality
of the prefixes implies equality at any valid input position. The
guard-to-read implication belongs to the elaborator's trusted reasoning.
The kernel checks vector equality, without an axiom about array access.

For direct reads and updates, the guard describes a decomposition into a prefix of
length `p`, a selected element and a suffix of length `q`. Here `p = i`
and the original length is `p + 1 + q`. The elaborator quantifies over
both lengths and the two indexed vectors. A direct read applies the
middle projection and checks its equality to the selected element.
The elaborator translates the update to
an operation that passes the same prefix and suffix to a reader with the
new middle value. The kernel checks the lengths through the argument
types and the read-back equality by reduction. This trusts the source
decomposition and the interpretation of the generated update. Replay
accepts a direct write and unchanged length. For the single-index
form it checks a read at that index.

For two ordered indices, split the input at the write. The observer
selects the prefix when the read is earlier, or the suffix when the
read is later. The kernel checks that the whole selected vector is
unchanged. This holds for all lengths, independently of the second
index. The elaborator is trusted to infer from the guard that the
read falls in the selected vector. The executable tests separately
check array behavior at the first, middle and final positions.

With an unordered pair the kernel checks preservation of both pieces
at once. It quantifies over an arbitrary type `C : U0` and observer
`f : Vec A p → Vec A q → C`. Applying `f` to the two untouched pieces
gives the same result before and after the update. Either projection
is an instance. This evidence supports the unchanged element read
both as a postcondition on the updated vector and as a scalar
return value. A receipt proving one order cannot cover this case.

The replay pass independently checks the guard. Its comparison fragment
observes only membership below zero, inside the vector or at or above
the length, plus relative order and equality between the two indices.
A vector of length two with indices from −2 through 3 represents every
possibility. In each of the three regions, two representatives suffice
to preserve the order of any two positions, including equality.
All 36 pairs are realizable. Checking every pair decides safety,
nonemptiness and the possible orders for this grammar. This argument
would no longer suffice with arbitrary constants or arithmetic. The
grammar check and this reduction belong to the trusted elaborator.

`certify` allows 500,000 kernel steps. `recheck` takes a fresh source
buffer and a budget for structural comparison and kernel checking.
Parsing and elaboration are outside the meter. Use trusted input with
the separate checker. The receipt binds the qualified declaration,
alias, proof and claim. A second valid body with the same length but a
different pushed value fails exact replay. Changes to whitespace and
other declarations need not affect the elaborated terms. The
connection from source to those terms still relies on the parser and
the elaborator. No source hash, code generator or runtime is certified.

## Compare replay with target execution

The [target gate](../../tests/verify/proof_targets.sh) builds a
[Boolean observation](../../tests/verify/decision_trace.rs.wvl)
from a rechecked two-argument theorem. It keeps the elaborated lets
and evaluates the guard and result terms by kernel normalization. The
trace encodes each eligible Boolean result in a separate bit. The fourth
input violates the guard and must trap. A changed but still valid law and
implementation must produce the new mask. A false law must fail before
artifact emission.

The [vector observation](../../tests/verify/vector_trace.rs.wvl) applies
rechecked witnesses for `fresh`, `extend` and `pair` in sequence, then
normalizes the four cells and encodes them in source order. A different
valid implementation preserves length and changes the trace. Both
runners reject malformed receipts before observing terms.

| Checked target execution | Boolean masks | Guard failure | Vector traces |
| --- | --- | --- | --- |
| JS | 6 and 12 | `requires failed` | 26 and 18 |
| TS, Go, JVM, CLR | 6 and 12 | Wavelet trap | Unsupported signature |
| BEAM | 6 and 12 | `wavelet_trap` | Unsupported signature |
| Wasm | 6 and 12 | `unreachable` | Unsupported signature |
| arm64-macos, x86_64-linux | 6 and 12 | Wavelet trap 1 | Unsupported signature |

On this Mac the Linux executable ran through amd64 emulation in Podman.
The unsupported vector builds must leave no artifact. A future port
that begins accepting vectors needs a positive trace comparison in
place of the negative probe. The checks compare individual executions.
They neither prove preservation by code generation nor package the
in-memory kernel checker into the target executable.

## Comparison with Idris 2 and Lean 4

These links identify specific language and library features that
informed the design. The examples above are written in Wavelet.

| Feature | Upstream precedent | Current Wavelet coverage and boundary |
| --- | --- | --- |
| Families indexed by values | [Idris 2 dependent types][idtypes], [Lean 4 indexed inductives][leanind] | The replay pass inserts one natural number index per vector argument. General source binders over arbitrary terms and user-defined inductive families remain open. |
| Right insertion | [Idris 2 Data.Vect.snoc][idvect], [Lean 4 Vector.push][leanvec] | A generated immutable push has a successor length. Ordinary source annotations still use a nominal collection type. |
| Half-open slice | [Idris 2 Vect.take and drop][idslice], [Lean 4 Vector.extract][leanslice] | The checked recursive loop copies a bounded range onto any initial accumulator. Generated take and drop callers also prove their clamped lengths. |
| Bounded prefix | [Idris 2 Vect.take][idtake], [Lean 4 Vector.take][leantake] | The target length is an integer argument. Bounds are explicit. The recognized loop also supports a nonempty accumulator. The separate LawSpec wrappers saturate signed counts. |
| Append | [Idris 2 vector concatenation][idappend], [Lean 4 Vector.append][leanappend] | The checked cursor loop computes a sum of two variable lengths. The kernel checks a structural recurrence on the unread suffix. Arbitrary vector concatenation expressions remain open. |
| Boolean-indexed return | [Idris 2 first-class types][idchoice], [Lean 4 Boolean recursor][leanchoice] | The witness uses a dependent Boolean motive and a vector family whose length can branch and nest. General computation over source types remains open. |
| Bounded indices | [Idris 2 Data.Fin][idfin], [Lean 4 Fin][leanfin] | The checker recognizes an added suffix, a guarded scalar read and preservation of a guarded position. There is no general source type carrying an arbitrary bound. |
| Lookup after push | [Lean 4 getElem_push_eq][leanlemmas] | A pushed element can be checked even after subsequent pushes. The kernel uses vector elimination. The prefix is also checked for guarded reads, as in [Lean getElem_push_lt][leanlemmas]. |
| Update and read back | [Idris 2 replaceAtSameIndex][idreplace], [Lean 4 getElem_set_self][leanset] | A direct update at one guarded index is checked. |
| Lookup elsewhere after update | [Idris 2 replaceAtDiffIndexPreserves][iddistinct], [Lean 4 getElem_set_ne][leanset] | The checker supports strict order and two bounded unequal positions. Arbitrary proof arguments for inequality and general source `Fin` types remain open. |
| Dependent pattern matching | [Idris 2 views and with][idviews], [Lean 4 induction and recursion][leanrec] | Replay builds elimination terms for Booleans and the final lookup. A general source pattern compiler for dependent motives remains open. |
| Equality | [Idris 2 replace and proofs][idproof], [Lean 4 reflexivity and rewriting][leaneq] | The kernel checks definitional equality and has transport. This elaborator uses reflexivity. There is no source rewrite tactic here. |
| Termination | [Idris 2 totality checks][idproof], [Lean 4 recursion][leanrec] | Proof functions in this fragment cannot call arbitrary functions. Kernel checking is metered. General source recursion with a termination argument remains open. |
| Erasure and ownership | [Idris 2 multiplicities][idmult] | Synthetic indices exist only during replay. Wavelet separately tracks linear resources. General source multiplicity-zero binders remain open. |
| Overloaded library operations | [Idris 2 interfaces][idinterfaces], [Lean 4 type classes][leanclasses] | Generated vector names identify these operations. The verifier does not search for user-provided instances or trust arbitrary library lemmas. |
| Proof authoring | [Lean 4 tactics][leantactics], [Idris 2 theorem proving][idproof] | Wavelet synthesizes this fragment's proof terms and rechecks them. There is no interactive tactic language or hole-filling environment here. |

## Reproduce

Run from the Wavelet checkout using a beta.12 seed. The temporary
directory must be fresh.

```sh
out=$(mktemp -d)
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$out/disabled"
wvl rebuild -o "$out/wvl"
"$out/wvl" rebuild -o "$out/rebuilt"
cmp "$out/wvl" "$out/rebuilt"
"$out/wvl" run tests/verify/vector.rs.wvl
bash tests/verify/vector.sh "$out/wvl"
bash tests/verify/vector_kernel.sh "$out/wvl"
bash tests/verify/vector_values.sh "$out/wvl"
bash tests/verify/vector_audit.sh "$out/wvl"
bash tests/verify/check.sh "$out/wvl"
bash tests/verify/kernel.sh "$out/wvl"
bash tests/verify/kernel_views.sh "$out/wvl"
bash tests/verify/vector_distinct.sh "$out/wvl"
bash tests/verify/index_bounds.sh "$out/wvl"
bash tests/verify/index_read.sh "$out/wvl"
bash tests/verify/octets.sh "$out/wvl"
bash tests/verify/scan.sh "$out/wvl"
bash tests/verify/classifiers.sh "$out/wvl"
bash tests/verify/conditional.sh "$out/wvl"
bash tests/verify/append.sh "$out/wvl"
bash tests/verify/clamp.sh "$out/wvl"
bash tests/verify/imported/check.sh "$out/wvl"
```

The source example returns 42. The first script compiles good and bad
declarations in seven syntax views, checks a 4,096-element JavaScript
example and requires rejected web builds to leave no output. The
second compiles the independent checker and mutates the source,
receipt identity, proof, claim, trust label and checking budget.
The third checks all five element types with both proof paths, including
signed boundaries, non-ASCII text and a change of concrete type. It
executes `UInt` through the CLI because the web profile omits it.
For text updates, each of the seven views must emit the same JavaScript
as the original. Replacing the payload with a different parameter must
fail before writing the module in each view.
The audit compares ordinary compilation and independent replay on
shadowed operation names, a record getter called `Bits_len`, unrelated
element types, higher-order or effectful calls, unsupported guards and
multiple postconditions. It also checks that rejection emits no file.
The next two scripts cover the existing [scalar and Boolean
checks](../finite-proofs.md). The view gate replays the same receipts
in both directions for all seven views. It covers Boolean, vector
and scalar results, including the standard byte reader. Every view
must reject both a read past the end and a postcondition confusing
a missing byte with a zero byte. The bounded scan must reject a read
at the exclusive end. The two-limit scan must reject a missing
input bound even if the requested end is still checked. Changing
either the equality test in `first` or the threshold in `asciiEnd`
requires a fresh receipt despite preserving its endpoint theorem.
For the digit classifier the same
receipt must work with either open or closed equivalent bounds. Adding
negative inputs to the implementation only must fail. Narrowing both
the claim and implementation produces a valid, different receipt.
The marker tests check both typed parameters and their order. A
changed comment style and a single mismatched operator literal fail.
Changing the operator literal on both sides or swapping the two
parameter declarations produces a fresh valid receipt. Old receipts
fail in both directions. For the scalar guard,
replacing `i != j` with `i < j` proves a new scalar read claim with
a narrower domain. The view gate also presents all three recursive copies
as `Lexer.trim` with the same vector alias and element type. Each
function independently certifies. A receipt for one must fail against
each of the others in both directions. Invalid variants read the
element at `depth`, which may be one past the end, or reverse the
subtraction in a slice. Both must fail to certify in every view.
The same gate replays both generated clamped callers from each view,
with an independent declaration of the copy in the same input.
A renamed copy must pass. A changed threshold, a helper that simply
returns the accumulator, or a swapped take and drop receipt must fail.
Each view also replays the generated Switch take helper with an enum
and with a local record. Renaming a case or changing a field type
preserves the length theorem but invalidates the old receipt.

The distinct update gate checks both orders on all five element types. It includes
thirteen negative controls on vector results and eight on scalar reads
for bounds, empty guards, index identity, unrelated vectors, unsupported
payloads and length changes. It compares
the emitted JavaScript for all seven views and executes every ordered
pair for a nine-element input and selected pairs at length 4,096.
The index bounds gate checks equivalent and changed guard receipts,
malformed scopes and all positions from −1 through the vector length
on inputs of length zero through five. The scalar read gate exercises
five element types, both equality orientations, malformed and valid
binding scopes, stale receipts, signed limits and seven source views.
The conditional index gate checks nested choices, distinct vector
lengths, all five payload types and twelve invalid implementations or
clauses. It rejects replacing a proof with one from an independently
valid declaration controlled by another parameter.
The append gate extracts the signatures and bodies of
[RunSources.append](../../compiler/driver/run.rs.wvl),
[WaveletKit.bindSources](../../compiler/driver/kit.rs.wvl),
[TypeState.appendNames](../../compiler/types/state.rs.wvl),
[SMT.combine](../../compiler/verify/smt.rs.wvl),
[Grammar.concatValues](../../stdlib/parsing/grammar.rs.wvl) and the append helper
generated from [LawSpec lists](../../tests/lawspec/units/lists.lawspec).
The SMT and generated declarations carry their own contracts. The
other four receive contracts in scratch. Three more helpers come
directly from the scalar projections above. Independent replay checks
all nine standalone declarations,
specializes their witnesses and rejects tampered receipts. Fourteen
mutations cover guards, length arithmetic, control flow, source identity,
read indices and recursion. Runtime tests exercise every cursor in
vectors of lengths 0, 1, 3, 8 and 64, including shared inputs.
The same gate checks the scanner loop, rejects ten mutations, tries
all depths from −1 to one past the end on inputs of lengths 0 to 12
and exercises three successive dedents through `Lexer.close_layout`.
Four more generated range helpers cover text, Booleans and signed
and unsigned words. The range checks reject fourteen mutations and
execute every pair of endpoints from −1 to one past the end for
lengths 0 to 6, with empty, populated and aliased destinations.
For `LawTerms.leading` the gate extracts the actual field and vector
declarations and the unchanged function body. It adds the contract
in scratch to preserve beta.12 bootstrap compatibility. Six mutations
cover the parameter order, range and recursive call. Execution checks
both bounds from −1 to one past the end for lengths 0 to 8.
All three loop forms and both bounded parameter orders compile in
seven views, each with a rejected mutation.
Syntax coverage does not imply runtime vector support on every backend.

The [classifier gate](../../tests/verify/classifiers.sh) runs the
[encoding checks](../../tests/verify/encoding.sh) on the actual library
modules. The [caller](../../tests/verify/encoding.rs.wvl) tries all 256
octets in each of five public cases, including the final byte of JSON
Unicode escapes with prefixes `000` and `FFF`. Independent replay
checks the same files and normalizes all 1,024 table entries plus
the hexadecimal accumulation witness. The 36 negative controls
include stripping each proof, changing a digit value, leaving a
hole in an interval and returning zero for invalid input. Even
matching edits to both sides must fail for unguarded subtraction
or a result outside the supported digit family. The fold tests
reject a changed multiplier, exchanged operands, weakened guards,
a one-bit-short output and a 64-bit composition. A positive 59+4
case reaches the signed maximum. A raw control tests both signed
limits and traps beyond them. Replay also refuses to substitute
a valid 8+8 split for a 12+4 split with the same output width.

For the bootstrap library the gate adds only contracts to `Octets.cont`, `blank`, `digit`, `alpha`, `punctuation`,
`op_pair` and `comment` in scratch. The parser built with those
definitions replays each one. The gate applies the checked trees at
concrete indices. Web execution covers −1 through 256 and both signed
extremes, including all 67,600 pairs of those values. Twelve styles
exercise each pair for comments. The exact 256-class boundary passes
and a 272-class declaration fails in both checkers.
The emitted modules must agree byte for byte across all seven views,
and a defect on negative inputs must prevent emission in each view.
Fifteen mutations include changes that agree on every byte but disagree
on one of the signed tails. Replacing both sides with a valid, changed
classifier also invalidates the original receipt.

The [scan gate](../../tests/verify/scan.sh) extracts the unchanged
`first` signature and body and adds its contract in scratch. The
bootstrap source and its callers stay unchanged. It compares 10,791
windows over strings of up to four bytes from a five-byte alphabet,
plus a longer all-space input and five rejected preconditions. Kernel
tests normalize empty, early-stop and full-length examples. Mutations
cover both bounds, byte identity, the guard order, a missing proof,
shadowed primitives, false postconditions and invalid recursive calls.
The seven views must agree on emitted bytes and reject an endpoint
read or a two-byte step.

The same gate checks the original `asciiEnd` body over 21,924
windows, including requests ten bytes ahead and the largest signed
integer. Six invalid calls cover negative or reversed intervals and
a starting cursor beyond the input. Fifteen mutations exercise the
two guards, postcondition, recursive call and byte read. Removing the
requested-end guard from a contract-free copy returns 128 for a limit
of 1 on 128 ASCII bytes. Removing the input guard instead attempts an
out-of-range read at 128. Kernel tests exercise both orders of the
minimum, equal and empty lengths, and reject vectors of the wrong
length. All seven views must refuse either missing upper bound.

The scan gate also invokes [window.sh](../../tests/verify/window.sh).
Run it independently with `bash tests/verify/window.sh "$out/wvl"`.
It exercises 22,100 byte slices across widths 0, 1, 10 and 64,
rejects sixteen caller and callee mutations, and executes escaped
text, character and byte literals through the compiler. A scalar
probe isolates the same addition and the reserve comparison from
the checked source. This reaches the exact signed boundary without
allocating an oversized input. The last valid cursor is `Int.max − 10`.
The next ten values fail the precondition and overflow if evaluated
without it. The full window declaration must fail proof checking when
the reserve comparison is removed, including in every source view.

The strict variant checks 1,028 padded lookups at four starting offsets,
including every following byte and the end of the input. Both checkers
reject eleven additional mutations. Removing the contract reproduces
four index errors from an empty input, a rejected first byte, a cutoff
below the backslash and a zero-width request. Seven-view replay also
rejects a changed first-byte premise even when it still permits progress.

The padding test compares 209,664 prefixes with the old UTF-8 decode
and append operation. It varies one octet over all 256 values at each
position, and also exercises direct scalar mapping for every suffix
of inputs up to ten bytes. Empty input, negative and oversized cursors,
overlong inputs, a missing sentinel and a stale length limit have
separate controls. Thirteen mutations must fail both checks. The
normalized proof must map an empty prefix to a space, and a single
backslash to that same byte followed by a space.

The composed check rejects ten mutations, including a call to a
second valid helper whose capacity is nine. The original ten-byte
helper remains in the module. Removing the composed claim lets the
call reach the failing precondition on a full prefix. A nonzero
starting cursor instead returns only the sentinel on a lone
backslash. Across seven views the replay test rejects mismatched
literals and insufficient capacity. It detects stale evidence when
both byte premises change together or the capacity increases.

The [octet gate](../../tests/verify/octets.sh) adds just the displayed
contract to a scratch copy of the standard library because beta.12
cannot bootstrap the new rule. The actual reader then runs inside the
parser that replays the complete library. It also checks the isolated
accessor, its normalized terms, fourteen mutations and seven source
views. Execution covers all 256 byte values, an empty input, both signed
extremes and indices just outside every tested buffer.

The [clamp gate](../../tests/verify/clamp.sh) reads generated calls
from the [signed-count laws](../../tests/verify/clamp.lawspec) and the
projection fixture. It replays four payload types, normalizes concrete
prefix and suffix results, and runs both functions at the signed limits
and around every split of vectors with lengths 0 through 9. It rejects
changed clamps, wrong calls and unverified or incorrect helper bodies.
The receipt test instantiates all three dependent branches, including
empty inputs, both equalities and two outside distances. It checks
normalized contents and rejects incorrect lengths in the kernel.
It also replays the generated Switch callers and a version with a
scalar-field record, rejects fabricated values, and checks the compiler
separately with both adapter declarations. For append, copy, take and
drop, each local declaration variant must compile and yield the same
proof and claim terms. The gate tries exchanging receipts in both
directions for a changed declaration kind, case, field, field type or
member order. A comment and a moved alias are positive controls.
Two-source replay checks
the real nested pair against `LawNumbers`. Negative controls include
a private or duplicate export, missing fields, mismatched modules,
a generated accessor collision, stale receipts, a skipped copy and a
changed clamp. A comment leaves the earlier receipt valid.

The [two-source project gate](../../tests/verify/imported/check.sh)
first exercises the CLI on both uncut files. It then builds a fresh
Wavelet project from the collection suite's pair and
list declarations, the original four helper bodies and the complete
`LawNumbers` file. It exposes those private operations to a typed
test entry. Project tests have no standard input, so the gate embeds
both source texts in a generated Wavelet module. It compares the
decoded bytes with the compiler inputs before each project run.

The [consumer](../../tests/verify/imported/consumer.rs.wvl) executes
`take` and `drop` on three records including the maximum `UInt64`.
It appends both pieces, compares the fields and rechecks all four
receipts using the embedded sources. Deleting either caller's proof
leaves the runtime example intact but fails the project expectation.
Advancing the cursor by two fails ordinary compilation. This gate
checks the staged source pair. Normal project builds are unchanged.

The [projection gate](../../tests/verify/projection.sh) exercises a
[consumer](../../tests/verify/projection.rs.wvl) of the generated model,
including maximum unsigned values, repeated bits, and signed boundaries.
It checks both private helpers on four list types, rejects a skipped element
before generating code, and runs six LawSpec units in JS and Chrome, including list patterns
and compound fallbacks.
The native scalar targets still reject vector signatures.

```sh
bash tests/verify/projection.sh "$out/wvl"
```

The optional dependency gate requires
[Z3](https://github.com/Z3Prover/z3) reporting exactly
`Z3 version 5.1.0 - 64 bit`, as required by
[Verification.discharge](../../compiler/verify/replay.rs.wvl).
It rejects a mutation of the real helper, tests each exit pair for both
claims and checks a concrete counterexample, an unknown answer and a
wrong solver version.

```sh
bash tests/verify/dependency.sh "$out/wvl"
```

For the target gate, install the [platform tools](../targets.md) and
configure `WVL_AMD64_IMAGE` for emulated Linux if needed. Use one of
these commands in the same shell. The second limits the run to JS and
Wasm.

```sh
bash tests/verify/proof_targets.sh "$out/wvl"
bash tests/verify/proof_targets.sh "$out/wvl" js wasm
```

[finite]: ../../compiler/verify/finite.rs.wvl
[evidence]: ../../compiler/kernel/vector.rs.wvl
[idtypes]: https://idris2.readthedocs.io/en/latest/tutorial/typesfuns.html
[idvect]: https://github.com/idris-lang/Idris2/blob/main/libs/base/Data/Vect.idr#L189-L201
[idfin]: https://github.com/idris-lang/Idris2/blob/main/libs/base/Data/Fin.idr
[idviews]: https://idris2.readthedocs.io/en/latest/tutorial/views.html
[idproof]: https://idris2.readthedocs.io/en/latest/tutorial/theorems.html
[idmult]: https://idris2.readthedocs.io/en/latest/tutorial/multiplicities.html
[idinterfaces]: https://idris2.readthedocs.io/en/latest/tutorial/interfaces.html
[leanind]: https://lean-lang.org/theorem_proving_in_lean4/Inductive-Types/
[leanvec]: https://github.com/leanprover/lean4/blob/master/src/Init/Data/Vector/Basic.lean#L136-L137
[leanfin]: https://lean-lang.org/doc/reference/latest/Basic-Types/Finite-Natural-Numbers/
[leanlemmas]: https://github.com/leanprover/lean4/blob/master/src/Init/Data/Vector/Lemmas.lean#L828-L844
[leanrec]: https://lean-lang.org/theorem_proving_in_lean4/Induction-and-Recursion/
[leaneq]: https://lean-lang.org/theorem_proving_in_lean4/Quantifiers-and-Equality/
[leanclasses]: https://lean-lang.org/theorem_proving_in_lean4/Type-Classes/
[leantactics]: https://lean-lang.org/theorem_proving_in_lean4/Tactics/
[idreplace]: https://github.com/idris-lang/Idris2/blob/main/libs/base/Data/Vect.idr#L244-L251
[leanset]: https://github.com/leanprover/lean4/blob/master/src/Init/Data/Vector/Lemmas.lean#L1183-L1195
[iddistinct]: https://github.com/idris-lang/Idris2/blob/main/libs/base/Data/Vect.idr#L248-L252
[idchoice]: https://idris2.readthedocs.io/en/latest/tutorial/typesfuns.html#first-class-types
[leanchoice]: https://lean-lang.org/doc/reference/latest/The-Type-System/Inductive-Types/
[idappend]: https://github.com/idris-lang/Idris2/blob/main/libs/base/Data/Vect.idr#L178-L186
[leanappend]: https://github.com/leanprover/lean4/blob/master/src/Init/Data/Vector/Basic.lean#L213-L218
[idtake]: https://github.com/idris-lang/Idris2/blob/main/libs/base/Data/Vect.idr#L94-L100
[leantake]: https://github.com/leanprover/lean4/blob/master/src/Init/Data/Vector/Basic.lean#L230-L235
[idslice]: https://github.com/idris-lang/Idris2/blob/main/libs/base/Data/Vect.idr#L94-L114
[leanslice]: https://github.com/leanprover/lean4/blob/master/src/Init/Data/Vector/Basic.lean#L222-L227
