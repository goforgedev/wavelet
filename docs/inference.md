# Scalar inference

Use `_` in a function header to ask the compiler to infer a scalar
parameter or result. Each occurrence starts as a fresh variable. A module
that declares or imports a type named `_` keeps the ordinary type name.

```rust
fn choose(flag: _, x: _, y: _) -> _
{
    if flag { x } else { y }
}
```

The condition fixes `flag` to `Bool`. Unification equates the types of both
branches with the result. The inferred scheme is equivalent to
`fn choose<T>(flag: Bool, x: T, y: T) -> T`. In a body such as `x + 1`,
the operator requires `Int` for both `x` and the result.

[The compiler](../compiler/driver/scalars.rs.wvl) solves each open
definition from its body, without observing the types its consumers
happen to request. Each non-recursive call inside an inferred body gets
fresh variables. An active call uses the same parameter and result
variables for the recursive edge, including a back edge through another
local definition. The occurs check rejects a variable equated with a
function containing itself, such as `x(x)`. A result variable with no
input determining it is ambiguous and needs an annotation.

The inferred interface enters the same expansion and checking passes
as an explicitly quantified function. Modules can import its functions
and select different instances at each call. For example, with a pure
identity function `same`, the following use sites infer independent types.

```rust
let local = same;
let flag = local(true);
let n = local(42);
if flag { n } else { 0 }
```

[Local generalization](../compiler/driver/deduce.rs.wvl) is restricted to
pure scalar families used in saturated direct calls. The binding can be
a bare function name, a conditional selecting two such names, or a
partial application fixing one or two leading scalar arguments.
A second alias can refer to the first. This works in both explicitly typed
and inferred function bodies. In an inferred body, aliases are local to
one activation of the type checker. A recursive alias reuses the active
type. Ordinary value bindings remain monomorphic. The pass leaves invocation
arguments in place, including effectful arguments. It never copies a
computation, a captured value or a linear owner into multiple calls.
Escaped family names and effectful family aliases need explicit
specialization. The alias pass conservatively declines
functions containing contracts, pattern matching or conflicting binders.

## Binding leading arguments

The [partial example](../tests/inference/partial) imports the inferred
`choose` above. The caller can select the first argument once, using
its own inferred parameter.

```rust
let pick = choose(flag);
let ok = pick(true, false);
let value = pick(x, y);
```

The binding records one type for the captured expression. Each use
unifies that shared type with the first input of a fresh instance. For
example, after `let p = project(a)` with `project<A,B>(a:A,b:B,c:A)->A`,
`p(true, 9)` and `p(7, 12)` can use different types for `B`. Together
they force `a` to be an integer. A further `p(3, true)` is invalid.

A [two-argument prefix](../tests/inference/prefix/main.rs.wvl) can fix
two policy flags while keeping the payload polymorphic.

```rust
let pick = route(true, false);
let keep = pick(true, false);
let total = pick(42, 0);
```

Here [route](../tests/inference/prefix/ops.rs.wvl) infers the scheme
`(Bool, Bool, T, T) -> T`. Each complete call gets a fresh `T`.
A type variable shared with a captured argument keeps its original type
across every call. For example, binding `f = second(false, 0)` for
`second<A, B>(flag: Bool, x: A, y: B, z: A) -> A` fixes both `x`
and `z` to Int but leaves `B` free.

Specialization evaluates the leading expressions once in order at the
binding and passes their scalar values to each complete call. A second
capture uses a local named after the binding with suffix `_waveletSecond`.
If that name already occurs in the function, even as an unresolved use,
the compiler conservatively declines this specialization.
The [capture test](../tests/inference/capture.rs.wvl)
checks evaluation order and counts across targets. Only a direct call
fixing one or two arguments of a pure named family qualifies.
It needs at least one use and every use must supply all remaining arguments. Bare uses,
discarded bindings and further partial applications are excluded from
this rule. An explicitly effectful client can compute the scalar using
its own effects. The [measured test](../tests/inference/measured.rs.wvl)
consumes an owner once, audits its value, then uses the selected flag
with a separately annotated vector-length proof.

## Choosing a function at runtime

A local binding can select between two pure scalar families with the
same type scheme. In this [example](../tests/inference/conditional),
`first` has an explicit signature and `last` has an inferred one.
The two calls to `select` independently instantiate its type.

```rust
fn route(flag: _, x: _, y: _) -> _
{
    let select = if flag { first } else { last };
    let taken = select(true, false);
    let value = select(x, y);
    if taken == flag { value } else { x }
}
```

The compiler checks both functions against the same arrow at each call
in an inferred body. Specialization compares fixed input and result
positions and varies each scalar parameter independently. Each parameter
must occur in an input. The conditional supports one or two type
parameters in matching positions. Different parameter names are fine.

The compiler keeps the Boolean test at the original binding, even when
the selected function is unused. Each saturated call evaluates one branch
and its arguments. In an explicitly effectful caller the test can itself
perform effects. [The trace](../tests/inference/order.rs.wvl) checks that
the test runs once and both arguments run left to right once. The result
of this transformation cannot escape as a function or be used as a
Boolean. A conservative syntax budget of 8,192 nodes per transformation
bounds expansion of nested calls. The compiler declines specialization
if that budget is exhausted.

## Scope and evidence

This is a rank-one, first-order scalar subset. The interface supports up
to two independent parameters ranging over Int, Bool, Char and Text.
Use explicit annotations for effects, refinements, owners, callbacks and
nominal types. Bodies with inferred headers can use scalar literals,
operators, conditionals, local values and calls to open or explicitly typed
scalar definitions in the same module. They can also call explicitly
imported public scalar functions with pure signatures. A provider solves its
own open definitions first. Consumers use only the selected parameter and result
types, allocating a fresh namespace for each use. They cannot fix an
ambiguous result in the provider. Import cycles that need an unresolved
signature fail, as do calls through missing, private or ambiguous names.

The solver bounds each search to 256 fresh allocations and 24 active
definitions, each with at most 64 top-level syntax parts. Import resolution
allows 32 additional file passes. This implementation does not infer
arbitrary higher-order interfaces or polymorphic recursion. Generic
applications specialize at compile time. The target still determines
which entry signatures are executable. The Unicode test uses text
internally and returns an integer on every target.

Run these tests at the repository root with the
[target toolchains](targets.md).

```sh
bash tests/inference/check.sh /path/to/wvl
bash tests/inference/principal.sh /path/to/wvl
bash tests/inference/imports.sh /path/to/wvl
bash tests/inference/conditional.sh /path/to/wvl
bash tests/inference/partial.sh /path/to/wvl
bash tests/inference/prefix.sh /path/to/wvl
```

The [provider](../tests/inference/principal/ops.rs.wvl) is checked alone
and with a [consumer](../tests/inference/principal/main.rs.wvl) supplied
first. The tests exercise both explicit and inferred families in seven
source views and nine compiled targets. They require rejected builds to
leave no artifact. The [three-module test](../tests/inference/imports)
checks provider-only, reverse dependency order and independent Bool, Int, Text
and Char calls through two layers. It also preserves ordinary nominal
underscore types and ignores unused imported effects during inference.
