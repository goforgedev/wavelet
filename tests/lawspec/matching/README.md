# Context for match results

Use a checkout of standalone LawSpec at
`7f8df8192dd8368255819eddd1c7530644c8160b`. The script verifies the
original file digest and tests fresh temporary copies. Chrome is needed
only when using `--browser`.

```sh
export WVL_STDLIB=$PWD/stdlib
python3 -B tests/lawspec/matching/pinned.py "$WVL" \
  "$LAWSPEC/examples/specs/matching.lawspec" --browser
```

The test checks reconstruction of lists, nested optional values and
either values. The final law compares two orders of matching arms with
explicit signed 8-bit result annotations. Changing each of the four
results independently must falsify the corresponding law. Missing arms,
duplicate patterns and binders, type mismatches and an out-of-range
literal must leave no generated file.

The checker can take an expected result type from a directly compared
local variable or from an explicit `((first matching ... end case) :: T)`.
It examines up to 256 tokens for that context. The normal arm, expression
and comparison checks still run. Arbitrary expressions on the right do
not provide an inferred type.
