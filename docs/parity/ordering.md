# Go comparison and sorting

The [operation ledger](ordering.tsv) covers the 21 package-level functions
that `go doc -all` reports for `cmp` and `sort` in 64-bit Go 1.26.5.
Eleven have partial matches. Ten are missing from the three Wavelet
modules in this profile. Type declarations, receiver methods and other
backends remain outside this check. Both package references are partial.

These are additional entries beside the
[portable library ledger](../roadmap/reference/library-coverage.tsv).
The two ledgers use some of the same Wavelet modules. The
[Go oracle](../../tools/parity/ordering/oracle.go) calls `cmp` and `sort`
directly, with its own inputs and counts. It does not reuse measurements
from `slices`.

## Verified behavior

The oracle supplies 225 text pairs, including NUL, combining marks,
supplementary characters, and characters whose ordering differs between
UTF-16 and UTF-8. Comparison and the sign of the result account for 450
checks. The sign check is a derived use of `TextSearch.compare`.

The other 4,550 comparisons use signed 64-bit integer and scalar text
vectors of lengths 0 through 129. The
[runner](../../tools/parity/ordering/compare.mjs)
checks empty, tied and out-of-range searches. Decimal encoding preserves
every bit of integer extrema. Stable sorting uses a comparator based on
Unicode scalar count.

Three differences matter to callers.

- Go sorts its slice in place. Wavelet returns a sorted value and leaves
  the input intact. The runner freezes each original input and verifies
  it after sorting.
- Wavelet validates order when constructing a reusable search index.
  Both index constructors reject an unsorted pair with `requires failed`
  on the web target. Go's search helpers require sorted input. The oracle
  only calls them after sorting.
- The checks for `Find` and `Search` use ascending integer comparisons.
  They do not establish support for arbitrary monotone predicates.

The runner also compiles a scratch mutation that treats an equal integer
as less than the target. It must fail the `sort.SearchInts` comparison.
A failed compile does not count as detecting the change.

## Replay

Use a rebuilt compiler, Node and Go 1.26.5 on a 64-bit host. The runner
compiles ES modules with `wvl web` and executes them under Node. Go runs
offline as the reference. This gives no other compiler target credit.

```sh
python3 -B tests/library/evidence.py "$WVL"
```

Without a compiler argument the tests only check the saved metadata.
The [receipt](ordering.json) records the Go reference pin, toolchain
version, compiler digest, input digests, oracle corpus digest and
operation counts. A replacement compiler may replay the same corpus.
To record a fresh run after reviewing changed sources, use

```sh
python3 -B tools/parity/ordering.py --record --wvl "$WVL"
python3 -B tests/library/evidence.py
```

Changing the [upstream pin](../roadmap/reference/pins.json) requires an
explicit review of the Go version and revision in
[the checker](../../tools/parity/ordering.py).
