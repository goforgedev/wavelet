# Checking induction and indexed data

The six `stream.*.wvl` files use the historical process calculus.
The npm compiler does not check this infinite-stream equivalence,
including its progress and fairness assumptions.

From the source root with npm beta.15, try these supported checks.

```sh
wvl kernelcheck examples/kernel/append.json
wvl verify --entry ReadOther.after --vector Items tests/verify/other_index.rs.wvl
```

The first checks a closed append proof. The second checks that updating
one [vector position](../../tests/verify/other_index.rs.wvl) preserves
the element at a distinct valid index. Neither proves stream equivalence.
