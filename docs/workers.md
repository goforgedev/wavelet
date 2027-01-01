# Node worker threads

From a Wavelet checkout with Node 26 and the rebuilt compiler, build the
host and its [delivery policy](../stdlib/resources/delivery_gate.rs.wvl)
side by side in an empty directory.

```sh
out=$(mktemp -d)
wvl run stdlib/node/workers.rs.wvl > "$out/workers.mjs"
wvl web WorkerGrants stdlib/resources/worker_grants.rs.wvl -o "$out/grants.mjs"
wvl web DeliveryGate stdlib/resources/delivery_gate.rs.wvl -o "$out/gate.mjs"
wvl web ResourcePool stdlib/resources/pool_protocol.rs.wvl \
    stdlib/resources/pool.rs.wvl -o "$out/pool.mjs"
```

## Run a Wavelet task

The task module exports one `run(input)` function. Compile the
[example](../tests/resources/workers/task.rs.wvl) and emit its entry
point beside the host. This worker doubles a signed integer.

```sh
wvl web Double tests/resources/workers/task.rs.wvl -o "$out/task.mjs"
wvl exec NodeWorkers.workerEntry stdlib/node/workers.rs.wvl > "$out/task-entry.mjs"
```

The [host](../stdlib/node/workers.rs.wvl) exports `runWorker(entry, payload)`.
Give it a trusted local worker file URL and structured-cloneable input.
It returns a promise. In the web representation, a Wavelet `Int` is
a JavaScript `BigInt`. Run the following as `main.mjs` in that directory.

```js
import {runWorker} from './workers.mjs'
const entry = new URL('./task-entry.mjs', import.meta.url)
console.log(await runWorker(entry, 21n))
```

The generated entry imports `run` from `./task.mjs`, supplies
`workerData` and sends the result through `parentPort`. A custom
Node worker may also implement this protocol.

Send one message with just the `result` field, after successful cleanup.
The listener closes over its own route. A message cannot select a slot,
supply a generation or signal termination. The host requires a valid
acknowledgement, no failure and Node's exit event with code zero.
A missing, malformed or repeated result, a worker error and a nonzero
exit all reject the promise. If construction throws before a worker
starts, the promise rejects directly. A sent result alone cannot release
a worker that still has open handles.

## Bound outstanding work

```js
import {openWorkerPool} from './workers.mjs'
const entry = new URL('./task-entry.mjs', import.meta.url)
const queue = await openWorkerPool(entry, {capacity:2, limit:8})
try {
    console.log(await Promise.all([queue.submit(3n), queue.submit(5n)]))
} finally {
    await queue.close()
}
```

The host runs a new thread per grant. The [Wavelet pool](../stdlib/resources/pool.rs.wvl)
supplies admission, waiting order, generation checks and shutdown. Capacity
is 1 to 256 and the waiting limit is 0 to 256. Defaults are 1 and 0. A
full queue rejects the new submission. The host snapshots each input with
`structuredClone`. Shared buffers still share memory. The owner, one-use
tasks and routing keys stay in the supervisor. `snapshot()` returns the
held count, waiting count and stopped flag from the last dispatch.

An unconfirmed job permanently retires its slot. Healthy slots keep
serving in arrival order. Losing the final slot closes the pool and
rejects pending work. Calling `close()` also rejects waiting work and
waits for the active workers to exit. Repeated calls return the same
promise.

## Grant one task a named text snapshot

The supervisor chooses a trusted local file or existing text. It creates a
revocable token and maps a name to that token in the options of one call.
The [task](../tests/resources/workers/read.rs.wvl) imports
[WorkerData](../stdlib/node/worker_data.rs.wvl) and calls
`read(name, fallback)`. The name only selects an entry in the task's map.
The adapter never opens a path supplied by the task.

Declare `needs { TaskData }` on every function that reads or calls a
reader. A callback bound to a name has type
`fn(Text) -> Text needs TaskData`. The web compiler checks the reserved
`WorkerData` declaration for exactly one member,
`fn read(Text, Text) -> Text needs { TaskData }`, in
`wavelet-node/worker-data.mjs`. It rejects renamed, retyped or unannotated
declarations and alternate spellings containing the package segment and
ending in the worker entry name, including ASCII case variants.
The effect records the ability to request data. The supervisor decides
whether the caller can read each particular snapshot. Dependency resolution
and other foreign code remain trusted.

Build the host as above, then compile the example beside its own entry.

```sh
mkdir -p "$out/read" "$out/node_modules/wavelet-node"
wvl exec NodeWorkers.workerSource stdlib/node/workers.rs.wvl \
    > "$out/node_modules/wavelet-node/worker-data.mjs"
wvl exec NodeWorkers.workerEntry stdlib/node/workers.rs.wvl \
    > "$out/read/task-entry.mjs"
wvl web ReadSource stdlib/node/worker_data.rs.wvl \
    tests/resources/workers/read.rs.wvl -o "$out/read/task.mjs"
```

Run this example in `$out/main.mjs`. It grants the task access to a copy
of the small generated entry script. The second call receives the fallback.

```js
import {readFile} from 'node:fs/promises'
import {createSource, runWorker} from './workers.mjs'

const entry = new URL('./read/task-entry.mjs', import.meta.url)
const token = createSource(await readFile(entry, 'utf8'))
const sources = new Map([['script', token]])
console.log(await runWorker(entry, 'script', {sources}))
console.log(await runWorker(entry, 'script'))
token.revoke()
```

Both `runWorker(entry, input, {sources})` and `queue.submit(input, {sources})`
copy the map on submission. A name contains 1–128 ASCII letters, digits,
periods, underscores or hyphens. One token holds up to 65,536 UTF-8 bytes
of well-formed text. An empty string is a valid result. A forged token or
a token already revoked at submission causes rejection. Revoking a token
denies subsequent reads across **all** queued and running tasks sharing it.
Use separate tokens when revocation must be independent. Already released
bytes and copies made by a worker remain available to their recipients.

Each granted thread receives its own message port. The generated entry
unwraps `workerData.input` for the task. Without a source map it receives
the ordinary payload. The worker's synchronous read waits for at most 30
seconds per request. Missing, revoked, refused or unanswered reads return
the caller's fallback. Use a task deadline to bound the whole task.

The supervisor retains the route, token table and bytes. When serving each
request it checks that the token still exists, the job is active and the
opening, slot, generation and clock satisfy the
[Wavelet policy](../stdlib/resources/worker_grants.rs.wvl).
Cancellation, failure, acknowledgement or expiry ends access. The parent
closes the channel at exit. The slot remains held through the join.
A trusted worker must keep its port private. The host mediates only this
data channel. Node still permits file access and other ambient operations.

## Cancellation and deadlines

Both `runWorker(entry, payload, options)` and `queue.submit(payload, options)`
accept an optional AbortSignal and timeout in milliseconds.

```js
const controller = new AbortController()
const task = queue.submit(21n, {signal:controller.signal, timeoutMs:5000})
```

Call `controller.abort()` to cancel. Handle the rejected promise.
Cancellation yields `AbortError` and timeout yields `TimeoutError` unless
an earlier worker failure has already supplied the rejection. A timeout
is a positive integer up to 2,147,483,647. Zero or omission disables it.
A queued job's clock starts at grant. It covers startup, execution and
the interval between a result and the parent's observation of exit.
The host uses monotonic ticks for `claimUntil` and `completeAt`.

| State at cancellation | Action |
| --- | --- |
| Before submission | Reject without allocating a request number. |
| In the queue | Remove the waiter through Wavelet's cancellation operation. |
| Granted before launch | Skip thread creation and complete the unused task. An expired deadline can still retire it. |
| Running or awaiting exit | Request termination, keep the slot occupied until exit, then retire it. |
| Exit already observed | Preserve the outcome. |

A timeout requests termination. It cannot guarantee a prompt exit from
blocking native code. The host cannot release a slot without termination
evidence once a worker starts. To bound shutdown, configure deadlines or
retain controllers for active submissions. A failed or cancelled job may
already have caused external effects. Reconcile them before any retry.

## Limits and checks

Worker code runs with Node privileges. Only use trusted entries. This is
a thread lifetime protocol on one host. It does not isolate untrusted
code, join descendants, establish durable side effects or survive a crash
of the supervising process.

Run the worker checks and the separate solver checks from this checkout.

```sh
bash tests/resources/workers/check.sh "$WVL"
bash tests/resources/pool/proof/check.sh "$WVL"
```

The first suite runs real threads, including a worker that replies and
then stalls, concurrent openings with identical labels and cancellation
before and after grant. Mutations must detect premature completion,
return of a failed slot and unnecessary retirement after cancellation
before startup. The first suite also runs the [grant laws](../tests/resources/workers/grants.lawspec)
with checked bindings and the compiled reader. For race tests, it delays
a real request listener in a private copy of the supervisor. Mutations that
ignore generation, acknowledgement, cancellation or expiry must fail.
The second suite checks the same compiled
delivery policy with Z3 and exercises a separate test supervisor with
simulated notices. See the [assumptions](../tests/resources/pool/proof/README.md).

## Run a pure calculation in a separate process

For scalar work requiring no file or service access, use a Wasm library.
Start from the four modules built at the top of this page. The process
adapter and scalar bridge must be trusted and deployed together.

```sh
cp tools/targets/{scalar,isolate}.mjs "$out/"
wvl build --target wasm-lib --entry Symbols.scale \
    tests/targets/wasm_library/scalar.rs.wvl -o "$out/scale.wasm"
```

Run this module from the output directory.

```js
import {readFileSync} from 'node:fs'
import {createSource, openCalculationPool} from './workers.mjs'
const bytes = readFileSync(new URL('./scale.wasm', import.meta.url))
const pool = await openCalculationPool(bytes, 'Symbols.scale', 'Int Int',
  {capacity: 2, limit: 4})
const amount = createSource('21')
try {
  const sources = new Map([['amount', amount]])
  console.log(await pool.submit([{source: 'amount'}], {sources})) // 42n
  console.log(await pool.submit([9n])) // 18n
} finally {
  amount.revoke()
  await pool.close()
}
```

The parent snapshots the library once and checks its public name, types
and absence of imports. A fresh Node process executes each job using the
fixed scalar adapter. The public API has no JavaScript entry argument.
The host resolves named grants only after admission and sends the selected
scalar values and Wasm bytes over the private IPC channel. Signed integers
use canonical decimal text. Boolean values use `true` and `false`.
A Char is a single Unicode scalar.

A revoked input cannot start a queued job or deliver a pending answer.
Revocation cannot erase a value that a running calculation already saw.
The supervisor waits for process closure before releasing capacity.
A failed job retires its slot. The execution deadline defaults to 5 seconds
and cannot be disabled. Queue waiting time is separate. The input module
is limited to 8 MiB.

The adapter starts with an empty supplied environment and checks
[Node permissions](https://nodejs.org/api/permissions.html) before
accepting work. This limits accidental host access. Use trusted compiler
output. The Node permission model does not contain malicious host code,
and this profile imposes no hard memory quota. The URL-based thread API
retains its existing host privileges. See the [execution tests](
../tests/targets/wasm_library/isolated.mjs) for the access, expiry, crash
and cancellation cases.
