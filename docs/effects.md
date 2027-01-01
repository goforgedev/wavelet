# Effects, cancellation and resource lifetime

Run the [effects suite](../tests/resources/effects/check.sh) with Node 26
and a local Wavelet compiler. The test builds fresh JS and worker modules,
uses private files and starts real worker threads. It requires no network
or external services.

```sh
bash tests/resources/effects/check.sh /path/to/wvl
```

## One-use callbacks and effect checking

The [stream example](../tests/resources/effects/local.rs.wvl) binds a
linear quota into a callback. Constructing that callback does no I/O.
Invoking it uses State to validate decoded input against an arena entry.
The caller also uses Streams to read the input grant.

```rust
type Continue = once fn(Bytes) -> Reply needs State

fn deliver(next: Continue, input: Reader) -> Reply needs { State, Streams }
{
    invoke(next, read_all_bytes(input))
}
```

The [compiler](../compiler/types/application.rs.wvl) retains the latent
effects during partial application. [Type equality](../stdlib/compiler/types.rs.wvl)
compares the declared effect names. Removing either required effect at
the call site or erasing the callback's State annotation fails the build.
So do duplicated, lost and conditionally consumed callbacks.

These are concrete effect lists. There is no effect variable quantifying
over an arbitrary caller row here. The program explicitly supplies the
rest of the computation as an ordinary one-use function. It cannot capture
a suspended stack or provide a general algebraic handler. LawSpec's
[per-law handlers](../tests/lawspec/dialects/check.py) cover a separate
pure selection mechanism.

## Arena and grant exits

[The executable checks](../tests/resources/effects/local.mjs) run every
input on the original saved artifact and on a copy observing actual
arena releases. The existing [file descriptor observer](../tests/resources/exits/observe.cjs)
checks OS closure before the process exits. Each run opens one granted
reader and finishes with zero live descriptors.

| Input | Program result | Released nodes |
| --- | --- | --- |
| Eight ASCII bytes | Accepted, length 8 | 2 after commit |
| Nine ASCII bytes | Declined, code −1 | 0 after rewind |
| Empty | Cancelled, code −2 | 0 after rewind |
| Invalid UTF-8 | Decoder exception, exit 1 | 1 during final cleanup |

The exception occurs with a write lease and checkpoint still open.
The observer checks the registry size, writer, nodes and marks after
release. Removing final cleanup must lose that observation. Reversing
the quota comparison must change the concrete result. The compiler also
rejects use after release, an expired write lease, access to a possibly
rewound node, reuse of a checkpoint and capture of an arena by an escaping
closure. See the [lifetime checker](../compiler/types/state.rs.wvl).

The typed replies describe ordinary program outcomes. Malformed input
still throws. The empty-input case is cooperative cancellation. The
runtime finalizer is scoped to the generated JS invocation. A hard process
kill cannot guarantee cleanup. The language does not infer general
region lifetimes or require explicit release of every arena.

## Concurrent interruption and named foreign input

The [worker](../tests/resources/effects/worker.rs.wvl) uses a one-use
callback and a named snapshot. The test first runs against the unmodified
[Node supervisor](../stdlib/node/workers.rs.wvl) and compiled Wavelet
pool, delivery and grant rules. Two independent Unicode and ASCII reads
succeed. Excess input and missing authority both produce a declined reply.
An already revoked token fails admission.

[The concurrency harness](../tests/resources/effects/worker.mjs) then
delays delivery to the supervisor's real authorization function. It
keeps the original message, reply buffer, listener and worker. Replaying
the first read on a reused slot must fail. A control substituting the
old generation for the current one must instead expose a successful read.
The test also holds two workers at their reads, cancels a queued job,
interrupts one live worker, revokes the peer's grant and submits another
job. It checks actual thread exit, detached abort listeners, zero held
and waiting slots and a successful result from surviving capacity.

The JS grant profile provides arena operations. The web worker uses the
separate [WorkerData](../stdlib/node/worker_data.rs.wvl) foreign module.
The foreign declaration, primitive and direct and indirect callers require
`TaskData`. Partial application carries this effect in the callback type.
[Regression tests](../tests/resources/effects/check.sh) reject missing
effects, altered signatures and aliases of the worker provider. The supervisor
checks each grant independently. The worker check does not confer host
isolation on arbitrary foreign code. Active abort
is a supervisor operation and does not run a user continuation after
thread termination.
