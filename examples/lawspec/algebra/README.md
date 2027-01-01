# Exact arithmetic in Python-flavored LawSpec

[This specification](algebra.py.lawspec) applies 19 quantified laws to
seven [Wavelet functions](../../../tests/lawspec/algebra/integer.rs.wvl).
It includes 23 examples. Addition crosses the unsigned 64-bit boundary.
For subtraction the two division laws have different solutions. To solve
`x - z = y`, return `x - y`. To solve `z - y = x`, return `x + y`.

Use a compiler rebuilt from this checkout after beta.13. From the
repository root, run

```sh
wvl spec test examples/lawspec/algebra/algebra.py.lawspec \
  --bindings tests/lawspec/algebra/integer.rs.wvl \
  --engine standalone --seed 42 --count 128
```

[The regression](../../../tests/lawspec/workflows/views.py) executes the
example through all eight syntax views. Changing only the right division
adapter must fail the corresponding subtraction law in each view.
[Additional tests](../../../tests/lawspec/algebra/) compare the original
file to its pinned digest and check small finite carriers exhaustively.

Converted from `examples/specs/algebra.lawspec` in the standalone LawSpec
repository at `7f8df8192dd8368255819eddd1c7530644c8160b`.
See the [license](LICENSE).
