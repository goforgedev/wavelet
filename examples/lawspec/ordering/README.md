# Validate an order before pricing it

[The specification](domain_modeling.py.lawspec) is Python-flavored
LawSpec. [The implementation](domain.rs.wvl) is Wavelet. The workflow
returns the first validation error and calls the pricing step only
when the order is valid.

Use a Wavelet CLI rebuilt after beta.13. From this directory, run

```sh
wvl spec test domain_modeling.py.lawspec --bindings domain.rs.wvl \
  --engine standalone --count 512 --seed 42
```

The order ID must be nonempty. A quantity must be between 1 and 1,000
inclusive. At 25 per unit, a quantity of 801 is valid but costs more
than 20,000. The tests distinguish a pricing error from a quantity
error. A separate law checks the first element of a nonempty list.

[The regression](../../../tests/lawspec/workflows/views.py) converts
this example through all eight views, checks for identical Python
output and runs the same laws in each view. It also makes the adapter
forge a quantity of 1,001 and expects the boundary check to fail.

The specification was converted from the standalone LawSpec reference
at revision `7f8df8192dd8368255819eddd1c7530644c8160b`, file
`examples/specs/domain_modeling.lawspec`. See [the license](LICENSE).
The implementation supports one concrete element type per generic
list wrapper. It rejects mismatched specializations. It does not run
parallel or asynchronous stages.
