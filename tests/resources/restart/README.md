# Reconcile SQLite effects after a supervisor crash

From the Wavelet root, use a rebuilt compiler and Node with synchronous
SQLite support. This test uses POSIX signals and ran on Node 26.8.1.

```sh
bash tests/resources/restart/check.sh /absolute/path/to/wvl
```

The [harness](run.mjs) owns every child and uses a disposable database.
It compiles [Restart](restart.rs.wvl) with the live Wavelet ResourcePool.
Each supervisor opens a fresh pool, claims one task for each durable intent
and retains its one-use tasks locally. No process-local owner or task is
serialized. The [test adapter](store.mjs) exposes fixed SQLite operations
through a [typed import](store.rs.wvl). It leaves the standard read-only
Node service unchanged.

## Failure window

The first supervisor owns generation 1. A separate [worker](actor.mjs)
accepts the third request and pauses. After SQLite confirms a write lock
and the observer sees only the first committed row, the harness kills the
supervisor with `SIGKILL` and joins it. The worker stays alive.

| Intent | State at crash | Result after takeover |
| --- | --- | --- |
| 1 adds 10 | Committed, no acknowledgement | Report the existing receipt |
| 2 adds 20 | Staged, uncommitted | SQLite rolls back, generation 2 commits |
| 3 adds 30 | Worker paused | Old worker fenced, generation 3 commits |

## Competing replacements

The harness authorizes two replacement processes to advance generation 1.
It waits for both processes to be ready, then sends both requests before
awaiting either result. The winner holds `BEGIN IMMEDIATE` until the
harness lets it proceed. The order of arrival determines who wins.

1. Wavelet checks the expected generation under the write lock and asks
   SQLite for a conditional increment. Both the increment and the work list
   remain inside the transaction. The other process gets `SQLITE_BUSY`.
   Neither process can dispatch work yet.
2. The harness kills the winner before `COMMIT`. The observer still sees
   generation 1. The remaining candidate and a new contender race for the
   same generation. Only the winner commits and opens a fresh pool.
3. The loser retries with its original authorization. Wavelet rolls back
   and reports `obsolete`. The old worker's operation has no receipt and
   must still be fenced. A mismatched payload is refused.
4. The harness explicitly authorizes a third generation while generation
   2 is alive. That older supervisor must reject both its remaining jobs,
   one with a receipt and one without. Generation 3 completes the last job.
5. Generation 4 must find all three receipts. The balance stays 60.

Each operation takes the SQLite write lock before checking the generation,
intent and receipt. The SQL account update also requires the matching
generation. The ID and positive amount identify the operation. The balance
change, effect row and receipt share a transaction. The observer checks the
balance and exact rows in both tables after each transition. Duplicate rows
are allowed in the effects table so a replay remains visible. The final
`PRAGMA integrity_check` must report `ok`.

## Bounded retries

The [receipt window](../../../stdlib/resources/receipts.rs.wvl) admits
positive integer IDs in the next three positions after a durable cutoff.
Out-of-order writes can fill those positions. A later ID waits until the
window advances. The cutoff is independent of the supervisor generation.
A client must distinguish an expired ID from a replay with a known outcome.

Only a current writer with the exact previous cutoff may retire a prefix.
A join on ID and amount counts matching receipts inside the prefix.
Distinct positive integer keys make the count equal to the prefix length
exactly when every position matches. The cutoff update and both deletions
share the write transaction. A missing ID or changed amount blocks pruning.

The test kills a process after both deletions and before commit. Concurrent
write and prune attempts see contention. After recovery, the old cutoff
and the matching receipts are intact. Once cleanup commits, even a new
intent with a retired identifier is refused. The audit log allows duplicates
and remains unbounded so that it can detect any repeated application.

## Finding the next safe cutoff

[ReceiptSearch](../../../stdlib/resources/receipt_search.rs.wvl) searches
for the last complete prefix under the same write lock. Its callback counts
matching pairs above the original cutoff through a supplied upper bound.
Every candidate after the first missing ID must have a short count. This
monotonicity allows binary search even with completed writes after a gap.
The final candidate is checked again before the transaction changes data.

The observer holds a read transaction through the writer's first COMMIT
attempt. The fixture requires SQLite to return BUSY with the writer
transaction still active. It signals the observer to release the read
lock and retries only COMMIT, with a two-second busy timeout. Unrelated
failures propagate and competing writer acquisition stays nonblocking.
Only the test adapter uses this barrier.

A second crash loses the acknowledgement after committing a partial
prefix. A new supervisor recovers the remaining jobs, including an
out-of-order receipt. It must finish with nine distinct effects. The
next supervisor observes an empty snapshot. The independent linear scan
checks every completion mask through width ten at both ends of the ID
range, plus five full-width cases. The maximum search uses 63 probes.

## Trust and limits

The harness decides who may try to replace which generation. A busy
candidate keeps the same authorization. A higher generation can supersede
a healthy supervisor. This protocol depends on one shared SQLite writer
lock, trusted participants that use the supplied generation and fixed SQL,
and a persistent, monotone cutoff with no ID reuse. The role checks in this
fixture do not protect against a malicious process with database access.

The test uses process loss on one host. It does not establish distributed
leader election, fairness, storage durability after power loss or recovery
of effects outside the receipt transaction.

## Checking the search against generated code

With Z3, Node and npm available, run this from the Wavelet checkout.

```sh
bash tests/resources/restart/proof.sh /absolute/path/to/wvl
```

The script compiles ReceiptWindow and ReceiptSearch, parses the emitted
web functions with Acorn in a temporary directory and checks ten claims.
The search invariant places the true last complete ID between the current
low and high bounds. It assumes an exact count from one snapshot. Above
the first gap, every count smaller than the candidate width is considered.

The initial call covers the entire bounded window. A singleton returns the
only answer without a read. Both recursive paths make exactly one read
and one call, keep the answer in range, and at least halve the distance.
The induction step uses the result for the smaller interval. Checked
arithmetic must fit signed 64-bit words on the path where it executes.
The proof also checks that retirement cannot reopen a past ID or exclude
a pending one. Five deliberately faulty programs must produce solver
counterexamples. An unknown answer fails the run.

The same command separately checks six [outbox decisions](../outbox/README.md)
and rejects three additional mutations.

The checker trusts the supported web runtime operations, the translator
and Z3. These claims do not establish the isolation of a database driver
or validate the outcome of a physical crash. The process tests exercise
the SQLite assumptions separately.
