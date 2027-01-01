# Partial operations and template parameters

Run these checks at the Wavelet root. Use an absolute compiler path in
`WVL` and the standalone LawSpec checkout at
`7f8df8192dd8368255819eddd1c7530644c8160b` in `LAWSPEC`. Only the second
command needs the external checkout. Its optional browser run needs Chrome.

```sh
export WVL_STDLIB=$PWD/stdlib
bash tests/lawspec/currying/partial.sh "$WVL"
python3 -B tests/lawspec/currying/pinned.py "$WVL" \
  "$LAWSPEC/examples/specs/currying.lawspec" --browser
```

The local fixture fixes leading inputs to unary and binary prelude
operations. Two uses of the same operation with different fixed values
remain distinct. The runner changes each implementation independently,
then checks that six ill-formed applications leave no generated file.

The external test checks the original source digest and uses fresh
temporary copies for each invocation. The original unit has three
quantified applications and four examples. The bindings add exact
integers, format an optional signed 32-bit port using two different
decimal conversions, and remove surrounding ASCII whitespace. Tests
replace addition, reverse formatting order and skip trimming. Eleven
ill-typed applications must fail before output. One changes Int32 to
Int64 where both lower to Wavelet Int.

The supported fragment binds concrete first-order functions on law
templates. A named operation may have a closed prefix of typed arguments
in parentheses. The remaining inputs and result must match the template.
The compiler generates a typed Wavelet helper for each prefix and passes
it to the generated law and guard. It can compose a partially applied
outer unary operation with a named unary inner operation. In expression
position the outer operation's fixed values must be individual tokens.
Arbitrary function-valued arguments within an arrow, captures of
quantified locals, and general higher-order inference remain outside
this fragment.
