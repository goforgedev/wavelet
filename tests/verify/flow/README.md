# A bounded queue under contention

Run this from the repository root with a rebuilt compiler.

```sh
python3 -B tests/verify/flow/check.py wvl
```

[Drain](drain.rs.wvl) opens a live [ResourcePool](../../../stdlib/resources/pool.rs.wvl)
with one slot and one waiting place. Request 1 acquires the slot. While
its worker holds a task, another request enters the queue. Returning the
task hands the slot to that request. Each handoff repeats the process
with a smaller budget. At zero the current task is returned and the
queue closes. There is no external driver or simulated owner.

## What is proved

* [Budget](budget.rs.wvl) gives the arithmetic part of the loop
  invariant. For remaining work from 1 through 256, the next value is
  nonnegative and strictly smaller by one. The new request ID stays
  between 2 and 257 and sums with the remaining work to 258. Thus as
  the rank decreases by one, IDs advance by one. Both declarations
  pass the packaged source checker and kernel replay against a Python
  spelling. The kernel checks the arithmetic fragment independently.
* Compiler ownership checks enforce one-use flow for the owner and task.
  State effects must be declared. Static negative controls omit the
  guard, stall, skip, overflow, alter request numbering, leak or consume
  a task twice, and omit a state effect.
* The proof of the scalar helpers assumes their preconditions. The
  stateful caller uses checked runtime guards. The kernel does not yet
  derive the caller's invariant, prove pool internals or certify the
  emitted JavaScript.

## What is executed

[The observer](observe.mjs) runs all 257 legal entry values on both
the original web artifact and a second copy that exposes its dispatch
table. It wraps existing functions while preserving arity. For every
iteration it checks the current owner, task identity, next rank, fresh
ID, queue and slot counts, and closure at zero. The instrumented runs
cover 32,896 handoffs and 33,153 returns. Four out-of-range values must
fail the entry guard. Two post-compilation mutations stall the rank or
omit the final release. Both must fail the observer.

These are exhaustive traces of this deterministic, clean-completion
schedule over its bounded input. They rely on the compiler, runtime,
observer, synchronous callback order and pool implementation. Faults,
other schedules, physical resource release and other backends remain
outside this check. The [separate pool checks](../../resources/pool/proof/README.md)
analyze additional transitions using Z3.
