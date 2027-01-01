# Bounded communication traces

Run `bash tests/pi/check.sh /absolute/path/to/wvl` from the source tree.
The gate uses Node worker threads (tested on Node 26) and the local
Wavelet standard library. It needs no network or reference compiler.

## Processes and observations

[PiAgent](../tests/pi/agent.rs.wvl) runs as compiled Wavelet in each
worker. It consumes a linear [ReplyEndpoint](../stdlib/pi/endpoint.rs.wvl)
by forwarding, replying or abandoning. The test transport delivers actual
MessagePorts via the [live endpoint host](../tests/live/worker/endpoint.mjs).
Every restriction allocates a fresh reply channel and cancellation cell.
A relay sends the private reply end to a worker outside its original
scope. The receiver can now reply. Neither a public correlation label
nor a detached port alias can grant the sender or a sibling this right.

The [oracle](../tests/pi/oracle.mjs) predicts a race by event order only.
For each of two parallel names, the public actions are cancellation C
and resolution D (reply or abandon). A relayed name also has an internal
move M before D. Earlier cancellation precludes each later action on the
same name. A move does not consume the client's right to cancel.
A reply is collected to port closure, including zero or multiple messages.

The gate runs all 24 direct and 180 relayed orderings, each with all four
reply/drop pairs. Every concrete result, including private move success
and the exact payload, must match the oracle. Then the observer hides the
private moves and physical names, retaining the public lane, action, win
flag and reply offsets from the input. Both languages must contain the
same 201 distinct prefixes including the empty trace. This checks finite
trace equivalence for this observer. It does not check bisimulation or
equivalence under every context.

## Additional checks and limits

- Two live input ports offer grants to a chooser. Either arrival order,
  cancellation of either or both offers, and unscheduled races must give
  at most one reply. A fresh activation recurses over 12 commands, carrying
  the number of successful prior reductions into later replies.
- Concurrent sends on separate workers and 32 cancellation races exercise
  the transport without imposing a particular worker speed. Terminating
  the owner after one of two replies preserves that prefix and leaves the
  second port silent. A replacement accepts a fresh grant only.
- The compiler must reject both sending and forwarding after transfer
  without producing an executable. Four independently compiled mutations
  must fail on an incorrect payload, lost forwarding, wrong recursive state
  and double delivery respectively.

The inbox, controller, route configuration and worker code are trusted.
The main enumeration schedules whole operations. It does not exhaust OS
scheduling, timings, message fragments, arbitrary recursion or network
failures. Partial delivery here means a strict prefix of complete replies.
This tests the supported endpoint API. The older standalone channel syntax
in `examples/channels/mobile.rs.wvl` still fails on `Sender` with this compiler.
