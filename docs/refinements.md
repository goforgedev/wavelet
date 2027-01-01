# Refinements through generated code

Run both tests with the [nine target toolchains](targets.md).

```sh
python3 -B tests/refinement/check.py "$WVL"
bash tests/verify/proof_targets.sh "$WVL"
```

[Bounded.scale](../tests/refinement/scale.rs.wvl) has a closed integer
domain from 0 through 255. Its body has no loops, helper calls or effects.
The compiler checks all intermediate arithmetic and the equation for
the result. Independent kernel replay must also succeed. Changing the
upper bound invalidates the original receipt. A self-call, an empty
domain and an incorrect result must each fail before artifact emission.

The runtime test enumerates the entire admitted interval. The recursive
test driver advances one unit per call and stops at 255. A Python
integer oracle compares all 256 printed values in order and the final
count. Both neighboring invalid inputs must trap, as must adding the
lowest valid result to the largest signed integer.

[ForeignInput](../tests/refinement/foreign.rs.wvl) feeds the same function
through Go's bit reversal. The foreign operation remains an external
assumption. The wrapper checks the result range at runtime. A separate
oracle reverses the binary digits in Python. Narrowing the wrapper's
postcondition must trap on 255, which the downstream guard accepts.
The other eight profiles must reject that Go import with no output.

[The second check](../tests/verify/proof_targets.sh) extracts expected
Boolean and vector observations from independent replay before target
execution. It tests changed claims and bodies, including unsupported
vector signatures outside JS. These experiments cover the named source
fragments. They do not prove termination of arbitrary programs, compiler
correctness or unrestricted foreign code. Linux x86-64 under emulation
remains distinct from physical host qualification.

## Two independent integer ranges

[Limits.combine](../tests/verify/box.rs.wvl) demonstrates replay for a
rectangle of two signed inputs. Declare each inclusive lower and upper
bound in its own `requires` clause, in argument order. Use a single
`proves` clause containing an affine comparison or a conjunction of them.

For an affine expression on a nonempty box, the extrema lie at corners.
The translator checks this syntax for every intermediate expression
before substituting the second input with its two endpoint literals. It
builds separate bit arithmetic and comparison obligations at both ends of
the first axis for each row. The kernel also checks nonempty ranges.
A disjunction can hold at both ends and fail in the interior, so this
rule refuses it. It also refuses recursion and products of variables.
These syntax and convexity checks are part of the trusted translation.

`python3 -B tests/verify/box.py "$WVL"` checks all seven syntaxes, calls
the independent receipt checker directly on 12 invalid inputs, changes
three valid sources to check stale replay and runs the generated web
function against 252 admitted input pairs and 68 adjacent invalid pairs.

## Boolean combinations as vector indices

The result length of a vector can now depend on a combination of Boolean
parameters using negation, conjunction or disjunction. The body and
length clause must retain the same selector syntax. The source checker
compares operands and identifiers. The kernel elaborator separately
translates each expression into Boolean eliminators, once in the index
and once in the term. It still checks the length of each arm. Constant
operands, arbitrary helper calls and unrelated selectors are outside
this rule. General user-defined indexed inductives remain open.

Run `bash tests/verify/conditional.sh "$WVL"` to check conjunction and
disjunction in all seven views, compare actual vector results, and
reject changed selectors, stale receipts and wrong lengths.
