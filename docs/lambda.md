# Lambda calculus and compiled closures

From the repository root, use a matching rebuilt compiler and the
[toolchains for all nine targets](targets.md). On Apple Silicon, set
`WVL_AMD64_IMAGE` to the local x86 Linux builder image. The complete
test requires every target and runs each process with a 90-second limit.

```sh
python3 -B tests/lambda/check.py /path/to/wvl
```

## Independent reduction checks

[The Python reference](../tests/lambda/terms.py) enumerates closed,
simply typed terms through six syntax nodes. A type annotation costs
zero nodes. Terms use two variable names, Boolean literals, application
and binders over Bool or Bool → Bool. Repeated names allow shadowing.
The generator builds types from the typing rules. The reducer substitutes
by name, renaming conflicting binders to fresh names before descending.
Indices appear only when encoding terms for the kernel and comparing
normal forms up to alpha equivalence.

For 7,068 named terms the reference finds 717 distinct alpha classes.
For each class it checks the inferred type, the beta normal form and
the type of that normal form with the compiler's emitted kernel. Including
the following edge cases gives 2,173 kernel jobs.

- Applying all four pure Boolean endomorphisms and their eta expansions
  to both inputs gives the same truth tables. Dropping a binder that
  occurs free in the function produces an open term and must fail.
  This tests extensional equality on a finite pure domain. It does not
  assert kernel eta conversion or eta for effectful or one-use functions.
- Ill-typed application and self-application fail. A chain of 32 identity
  applications exhausts a 20-step checking budget and succeeds with 50,000.
- Separately, [the reducer probe](../tests/lambda/lift.rs.wvl) gives the
  untyped looping term Ω directly to the low-level reducer, outside the
  typed checker. At 32 and 512 ticks the reducer reports exhaustion.
  Reducing `λy. (λx. λy. x) y` must preserve the outer variable.
  Removing the weakening step from a scratch copy of the actual Wavelet
  reducer changes this answer, and the test requires that failure.

## Compiled evaluation

[The portable program](../tests/lambda/portable.rs.wvl) captures records
by partial application. Its reusable view and its one-use owner both
take a singleton access key. The former is copied, passed and read
repeatedly. The latter consumes its payload once. Console events expose
left-to-right evaluation, sharing of the initial capture, the short
circuit and a bounded observation of a repeating transition. A separate
branch terminates before exhausting its budget. The bound is explicit
in the program. A hung process fails the test.

[The harness](../tests/lambda/check.py) calculates the expected events
with Python closures and an iterative loop. Each backend must emit the
exact original trace and preserve it under local renaming. A variant
reverses the captured fields, changes the selected view and takes another
loop step. Its distinct trace must match the corresponding reference
as well. Each target must refuse double application, dropped ownership,
reuse after capture, widening to a reusable function and escaping a borrow
before writing any artifact.

[Escaping closures and function composition](../tests/lambda/higher.rs.wvl)
also run through the JS and web module compilers. Reversing composition
must change the result. The other eight targets currently reject the
general function-returning factory. Their positive evidence covers the
checked record and singleton-key representation above. This suite does
not establish arbitrary higher-order lowering, full normalization,
physical allocation counts or a scheduler fairness guarantee.
