# Wavelet resource inventory

The [ledger](../tests/resources/inventory/surfaces.tsv) records 51
plain primitives, 24 extra grant primitives, effects, special forms, policy
fields, 44 browser registrations, 240 standard-library foreign signatures,
four bridge prefixes and selected host imports. Each row gives the surface,
classification and name, followed by the signature and implementation reference
where available. Grant rows are additions to the plain environment.
The compiler also adds a State primitive for resource identity outside
the seed schema. The compiler uses node:module to strip types from
its generated TypeScript when emitting a JavaScript Hegel project. Binding
code runs when the user executes the generated project.

Run from the repository with Node and the matching packaged compiler.

```sh
bash tests/resources/inventory/check.sh "$(command -v wvl)"
```

The [scanner](../tests/resources/inventory/scan.mjs) reads the embedded
compiler schema, checkout browser registrations and standard library. The
[check](../tests/resources/inventory/check.sh) diffs the ledger and verifies
that a synthetic unclassified foreign provider fails. Inspect a proposed change
before updating the ledger.

```sh
node tests/resources/inventory/scan.mjs "$(command -v wvl)" >/tmp/next.tsv
diff -u tests/resources/inventory/surfaces.tsv /tmp/next.tsv
```

This is a structural regression test. Review changes to registration syntax,
dynamic imports, foreign implementations and host permissions separately.
An unchanged signature can hide new side effects.

## Programs and grants

A function's `needs` declaration tracks effects. A module's `grants` marker
enables named primitives. Supply `--grants FILE` to the saved JavaScript
program to authorize named resources. Policy version 1 accepts `version`,
`maxTransfer`, `directories`, `readers`, `writers` and `programs`. Paths resolve
relative to the policy directory.

| Effect | Resource and lifetime |
| --- | --- |
| Console | `print` writes an integer to shared standard output. |
| Clock | `now` reads wall time in seconds. |
| Input | `read_chunk` reads 1 to 1,048,576 requested bytes from stdin, possibly short. The grants runtime disables it. |
| State | 21 arena, stack and buffer operations use memory. Writer leases exclude competing arena writers. Checkpoints are LIFO. Stale handles can fail. |
| Files | `directory`, `source_count` and `source_path` enumerate a sorted tree snapshot. `revoke_directory` retires access. `open_source` also requires Streams. |
| Streams | Named readers and writers support partial and whole transfers, close and revocation. Exclusive creation prevents overwriting an existing output. |
| Process | `tool`, `launch` and `revoke_tool` control synchronous execution. Argument construction and child status, signal and captured bytes are value operations. |

The JS runtime checks directory identity and file identity, excludes symlinks
and multiply linked files, and bounds traversal at depth 64 and 10,000 entries.
The compiler also checks for [conflicting live files](#file-contention).
Transfers are bounded at 1 MiB per operation and 32 MiB per stream. A smaller
`maxTransfer` forces partial I/O. Close handles promptly. Revocation can close
active streams, and the runtime cleans up remaining handles in reverse order.

A program grant names an executable, prefix and allowed argument vectors.
Launch uses no shell, an empty environment and the policy directory as cwd,
with a five-second timeout and bounded captured output. The executable retains
its OS privileges. Trust the policy author and executable.

The [probe](../tests/resources/inventory/access.rs.wvl) traverses a real
directory, copies bytes through a child, appends named input and creates
`abcde` with one-byte transfers. It checks `--audit-grants` for three opened
and closed streams, seven reads, five writes, one launch and zero active
handles. Removing the `Process` effect must fail compilation.
The probe also verifies denial without grants, a disallowed argument vector,
use after revocation, ambient input, and overwriting an existing file. The
same source must fail Wasm compilation without creating an artifact.

## Grant identity and lifetime

The structured checker distinguishes the name of a local variable from
the identity of its grant. The grant kind and literal policy name together
identify an authority. Opening the same named reader twice yields distinct
cursors. Closing one leaves the other usable. Revoking either revokes the
grant for both. Directory source streams share a parent that can revoke
them, but their cursors are independent.

The checker rejects the following operations when the relevant identities
are visible to the checker.

- Pass two handles for the same named grant to one call, including a handle
  forwarded through a helper or selected by a conditional expression.
- Use a closed cursor, use or reacquire a revoked grant, or use a known
  child reader after revoking its parent directory.
- Close or revoke different held handles across an `if` or `cases`
  expression. Both arms may close the same cursor. A helper may acquire
  and revoke a private grant in just one arm. That grant is then considered
  revoked after the join, so neither acquisition nor use is safe there.

The compiler resolves literal aliases, nested builtin `text_concat` calls,
literal Boolean branches and alternatives that all produce the same
constant. It compares decoded scalar sequences, so two spellings of an
escaped name can identify the same grant. Constant concatenation stops
when the combined internal representation exceeds 4096 characters.
Runtime input and unresolved names still require dynamic checks.

For computed names, functions in the JavaScript grants profile compare the
actual rights at entry. Two arguments cannot share a revocable grant. Passing
a directory and its child together also fails. Separate source cursors can
be passed together. This guard runs after evaluating arguments and before
the function body, so it cannot undo effects in argument expressions.

### How a helper affects its caller

The compiler tracks each grant parameter by position. It computes which
parameters a function closes, revokes or returns, which literal grants it
requires and which named authorities it revokes. It repeats this analysis
until the set stops growing, then checks each function against the result.
Declaration order is immaterial. The analysis follows imports, recursion,
local transfers, ordinary function references and explicit `invoke` calls.
It also checks whether evaluating a later argument closed an earlier one.

For example, the following call invalidates `first`. The second cursor
remains usable. Replacing `close_reader` with `revoke_reader` invalidates
both cursors and makes the final read a compile-time error.

```wavelet
module Example
grants
export main

fn stop(r: Reader) -> Unit needs { Streams }
{
    close_reader(r)
}

fn main() -> Int needs { Streams }
{
    let first = reader("input");
    let second = reader("input");
    let done = stop(first);
    byte_len(read_all_bytes(second))
}
```

The [factory tests](../tests/resources/returns/factory.rs.wvl) distinguish
a transfer from a fresh acquisition. If a function reads its first argument
and returns its second, only the second moves. Returning a new reader need
not move either input. A reader returned from a directory still depends on
the directory grant. The checker also substitutes literal names passed
through text parameters, including across imports.

The [callback tests](../tests/resources/callbacks/check.sh) pass read,
close and revoke operations through wrappers. When the callback and
forwarded arguments are known, the checker applies the selected operation
to the correct argument positions. A read can advance a cursor and leave
it usable. A close invalidates that cursor. Revoking its authority also
invalidates other cursors under the same grant. The tests cover recursive
wrappers, imports, reordered arguments and literal names.

Binding a known prefix defers effects until invocation. The checker
tracks literal names, aliases of those names and known function arguments
through nested partial application. A callback that acquires a reader
under a captured name also carries that authority into its result.
Branch-local captures stay within that branch. Capturing a mutable grant
or an escaping borrow is rejected.

A factory may return a known operation, including a private operation
from another module. For a single known target the checker follows
forwarding helpers, explicit invocations and ordered prefixes of Text,
Int and Bool arguments. When a wrapper reorders or aliases captured
names, the checker follows each one to its use. A revocation takes effect
on invocation. A returned reader keeps its known authority name.
Unsupported captures, unresolved prefixes and ambiguous targets fall
back to the unknown case.

An unknown callback may invalidate a matching grant argument if its
declared effects permit revocation. The checker rejects unresolved
effectful callbacks returning grants. These restrictions can reject valid
programs. Computed names, opaque closures and foreign operations still
need runtime checks or an explicit boundary.

### File contention

For a saved JavaScript grant application, a file can have multiple live
readers or one live writer. The runtime uses the device and inode reported
by the open descriptor. A different policy name, a directory source or a
renamed path cannot authorize a second conflicting access to that file.
Replacing the file at the original path creates a different identity.
Closing or revoking a grant releases its claim. Revocation remains scoped to
the grant and does not revoke independent read rights to the same file.

The check starts after the host opens the file and before the caller can
use its stream. Existing exclusive-create and symlink rules still apply.
This registry covers one invocation. Other processes and unrelated host
code do not participate. It provides neither a distributed lock nor atomic
publication of file contents.

### Function exit and handoff

A nested Wavelet function with the Streams effect owns the streams it opens.
When the function exits, the generated JavaScript releases remaining local
streams in reverse order. This includes an early return, cooperative
cancellation, an expired deadline or an exception. A successful return
transfers the returned stream to the caller after postconditions pass.
A failed postcondition transfers nothing. Passing a stream into a helper
does not by itself transfer ownership. An explicit close or revocation
removes that stream from the owning scope, even in a nested call.

The outermost invocation retains its existing cleanup guard. In the
`--audit-grants` output, `closed` counts successful closes, including those
inserted at nested function exit. `automatic` counts only final invocation
cleanup. It excludes generated closes at nested function exit.

The [exit tests](../tests/resources/exits/check.mjs) independently observe
OS descriptors. Ninety-six successive calls to a helper that opens a
reader peak at one descriptor. The tests check cancelled and expired
transfers, a real timed-out child, a nested handoff and rejected
postconditions. These checks do not cover asynchronous task cancellation,
forced process termination or hardware failure.

Run these checks with a compiler rebuilt from this checkout.

```sh
bash tests/resources/callees/check.sh "$WVL"
bash tests/resources/callbacks/check.sh "$WVL"
bash tests/resources/returns/check.sh "$WVL"
bash tests/resources/contention/check.sh "$WVL"
bash tests/resources/exits/check.sh "$WVL"
```

## Fresh identities

`fresh_resource() -> ResourceId` requires `needs { State }` and creates
an opaque identity. Copying it or passing it to a function preserves
equality. Two separate allocations compare unequal. A number cannot stand
in for an identity. This primitive allocates an identifier only. Access to
a resource requires its owner or grant.

The nine application targets can allocate, pass, return internally and
compare identities. The primitive is local to a running program. Do not
persist it, expose it as a credential or compare it between processes.

| Target | Identity representation |
| --- | --- |
| JavaScript, web and TypeScript | Fresh JavaScript symbol |
| Go | Pointer to a fresh nonempty private struct |
| BEAM | Fresh Erlang reference |
| JVM and CLR | Object of a private reference type |
| Wasm | Private checked counter in each module instance |
| arm64 macOS and x86-64 Linux | Checked atomic counter in each executable process |

Both counter implementations trap before wraparound. The scalar tests check
freshness through repeated calls, equality across aliases, rejected casts,
missing effects, arithmetic, ordering, printing and invalid entry results.
All nine targets run the [same slot protocol](../stdlib/resources/pool_protocol.rs.wvl)
used by the live pool. That covers checkout, release, capacity, retirement
and draining. The [scope tests](../tests/resources/portable/scope.rs.wvl)
also use the actual pool scope and comparison function to distinguish
replay from a live resource identity.
The [full pool](../tests/resources/pool/README.md) also needs
linear closures and maps and runs on the structured JavaScript and web paths.
Include both `pool_protocol.rs.wvl` and `pool.rs.wvl` in explicit input lists.

For bounded waiting, [open a queued pool](../tests/resources/queue/README.md).
An accepted return can assign the freed slot to the oldest remaining waiter
in the same operation. A retired slot stays unavailable for the lifetime
of that pool.

To transfer responsibility to a worker, [claim the grant](../tests/resources/tasks/README.md)
before processing another event. The worker receives a one-use task.
A copied receipt can no longer settle it. Uncertain completion removes
that slot from service while other holders keep their leases.

For timed work use `claimUntil`, `checkDeadline` and `completeAt`
as described in the [deadline contract](../tests/resources/tasks/README.md#timed-work).
Expiry keeps the slot held until the supervisor has stopped the worker.
Completion then retires it.

Use `inspectState` to run a stateful continuation with the next owner
and report. The [SQLite example](../tests/resources/transactions/README.md)
checks a real connection out again after a successful rollback. A lost
commit acknowledgement stops the one-slot pool before release. The
[optional proofs](../tests/resources/pool/proof/README.md) cover slot decisions, search and
queue progress in the web output under explicit assumptions.

Run `bash tests/resources/identity/check.sh /path/to/wvl`. The
[fixtures](../tests/resources/identity/) check literal and computed names,
rejection before a marker write, independent sibling reads, cleanup counts
and branch joins. Use a rebuilt compiler from this checkout. The beta.11
release predates these checks.

## Other authority boundaries

| Host | Contended resources and controls |
| --- | --- |
| [Browser](browser.md) DOM (96) | Page tree, events, timers, URL history, canvas, images and hit regions share a mount and event loop. Dispose listeners and timers with the mount. |
| Assets (22) | Fetch and cached slots share memory and network. Observe generations on replacement, cancellation and retry. Release unused assets. |
| Packed (16) and WebGL2 (36) | Typed memory, contexts, buffers, textures and programs compete for memory. Close stores, release GPU objects and account for context loss. |
| Storage (5) | Origin-local storage shares quota and keys across tabs. Scoped keys and fallback reads do not serialize concurrent writes. |
| [Node](node.md) FileHost (1) | Named startup UTF-8 resources use `--resource`, up to 64 resources and 64 MiB total. |
| [WorkerData](workers.md) (1) | A trusted worker can request a named UTF-8 snapshot up to 64 KiB per grant. Revocation stops later reads. The host cannot erase copies or restrict ambient Node permissions. |
| HttpHost (3) | Request query access and status share the synchronous loopback service. Supply transport security and authentication separately. |
| SqlHost (4) | Trusted SQL with parameters, up to ten immutable read-only attachments, 50,000 rows per statement and 64 results / 32 MiB per request. Release results. Request cleanup does not bound query CPU. Zstd expansion can consume temporary disk space. |
| [Go](go.md) (56) | Bits, Unicode, strings and path operations compute values. Path manipulation opens no files. |

[Foreign imports](interop.md) can delegate to JS/TS packages via dependencies
or `native:`, `jvm:`, `clr:` and `exec:` bridges. A foreign signature checks the
call shape. Packages and libraries run with host privileges. The executable
bridge has its own argument and timeout rules, independent of `Process` grants.
The compiler itself reads and formats sources, writes builds, starts tools,
and may run servers and tests. Run it and dependencies with suitable OS access.

[Target profiles](targets.md) differ. Console is the portable output surface
across the nine scalar targets. Wasm can import `wavelet.print`. Do not assume
the other eight targets provide JS named grants, stdin or wall time.

## Remaining contention

Each live `ResourcePool` now allocates a distinct identity. Callers can
reuse a numeric label. They still need to associate slots with actual
resources and return them before finishing the pool.
A lease alone cannot close a socket, interrupt a blocking SQL query or
synchronize another process. Physical connection and worker pools still need
capacity enforcement, cancellation, fair queuing, backpressure, draining
and leak reporting. Test these against the actual host under contention.
