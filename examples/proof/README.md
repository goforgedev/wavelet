# Checking a Boolean proof

The six `double.*.wvl` files use the historical reference grammar for
top-level laws. They are not programs for the npm runner. A bare
`wvl verify FILE` also lacks a declaration to check.

With the npm compiler from beta.15, run these from the source root
(or the installed package's `source/` directory with `wvl` on PATH).

```sh
wvl kernelcheck examples/kernel/involution.json
wvl verify --entry CheckedFlag.pick tests/verify/flag.rs.wvl
```

The first command checks a closed kernel term. The second checks
[a source postcondition](../../tests/verify/flag.rs.wvl) on a different
Boolean function. Neither translates the historical law automatically.
See [source proof limits](../../docs/finite-proofs.md).
