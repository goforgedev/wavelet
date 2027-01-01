# Algebra runtime checks

Run from the Wavelet checkout with an absolute compiler path in `WVL`.
Set `LAWSPEC` to a standalone LawSpec checkout at
`7f8df8192dd8368255819eddd1c7530644c8160b`. Only the pinned test needs that
checkout. The browser option adds a local Chrome run.

```sh
export WVL_STDLIB=$PWD/stdlib
python3 -B tests/lawspec/algebra/closed.py "$WVL" --browser
python3 -B tests/lawspec/algebra/pinned.py "$WVL" \
  "$LAWSPEC/examples/specs/algebra.lawspec" --browser
node tests/lawspec/algebra/exhaustive.mjs "$WVL"
```

The small fixture uses a model function. It checks the arity of generated
cases, changes the operation and an expected value independently, and
rejects ill-typed or extra arguments before generation.

The pinned test verifies the source digest and passes a fresh copy to each
invocation. Its seven Wavelet adapters use `LawNumbers.Exact` throughout.
The example contains 19 quantified laws and 23 examples. The test changes
addition, multiplication and the solver for the first argument of
subtraction separately. It also checks rejection of missing, out-of-scope
and mistyped operands.

The Boolean test uses the equations in standalone
`src/LawSpec/Prelude.hs` as its reference. It generates a Wavelet module and
calls the compiled public cases with every input tuple and truth table for
the operations used by that case. The fixture varies the tables through
test-only foreign bindings. Both Boolean constants are checked for laws
taking a value. All 27 instances must yield both passing and failing
verdicts, with 25,952 case comparisons in total.

The binary prelude applications here require named operations with a
single common carrier and equality. Element expressions are checked in a
closed scope. Arbitrary partial applications and higher-order templates
remain separate language features. Boolean agreement does not establish
the equations over every other carrier.
