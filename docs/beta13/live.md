# Where a calculation runs

For a public calculation, compile the same checked function into the
browser and into the service. Let the browser preview an answer from a
local snapshot. Let the service recompute on commit. Keep privileged
inputs and effects at the authority that owns them. A change of location
must never expand a program's permissions.

## What the catalog tells us

The [home page](https://www.mcmaster.com/) separates discovery, orders
and history. The [screws index](https://www.mcmaster.com/products/screws/)
narrows a large space by application and shape. The
[socket-head family](https://www.mcmaster.com/products/socket-head-cap-screws/)
has further dimensions, and the
[M6 view](https://www.mcmaster.com/products/socket-head-cap-screws/thread-size~m6-2/)
has an address of its own. It retains other axes such as thread spacing,
direction and length. In the observed snapshot, the M6 view showed 1,004
products and separate groups of 168 steel and 120 stainless socket head
screws. The two group counts cannot be used to reconstruct the full set.
Other profiles and uses remain possible. These are observations of public
pages. They reveal neither the site's internal stack nor its network
protocol. We used synthetic parts and independent rules in the test.

This suggests three different kinds of state.

* A **query** is a shareable description of the result, including units.
  Restoring a query should work on a fresh connection without replaying
  a click history. A part identifier is valid only inside the restored
  result. A hidden selection can otherwise produce an order for an item
  the user can no longer see.
* A **preview** is disposable. For each candidate value in facet F,
  replace F while retaining the other facets, then count the matching
  parts. Intersecting with the previous value of F instead makes every
  alternative appear empty. Separate the count of eligible SKUs from the
  counts of groups or descriptive tags, which may overlap. Stable row
  identity preserves keyboard position even when membership changes.
* A **decision** requiring private data must be revalidated. An
  availability read can be retried. An order needs a durable request ID,
  a recorded outcome and reconciliation after interruption. A screen
  revision cannot substitute for an order ID. See the separate
  [outbox experiment](../../tests/resources/outbox/README.md).

| Operation | Run it where | What crosses the connection | On interruption |
| --- | --- | --- | --- |
| Filter a complete public snapshot | Browser | Nothing during editing | Keep preview usable |
| Commit query, select part | Service | Typed facet values or identity, then render differences | Restore URL and clear invalid selection |
| Recount a large or private set | Service beside its data | Filter and aggregate counts | Discard stale totals |
| Read current availability | Authorized service | Selected ID and return ticket, then an answer | Cancel pending display and ask again |
| Place an order | Durable writer | Validated intent and idempotency key | Recover recorded outcome before retrying |

Only the small public catalog and a synthetic service-only availability
read are implemented here. There is no ordering service, account system,
catalog crawler or production database. Shipping every row is linear in
the number of rows and only appropriate for bounded public subsets.
A production catalog should cap page size, maintain indexed counts near
the data, send a revision with each snapshot and reject deltas whose base
is absent. A browser may compute a result from the loaded page but cannot
infer counts over an unloaded population.

## Working with part of a result

Open `/?limit=2` in the [Phoenix example](../../tests/live/phoenix).
The service sends the first two matching rows and the counts for
the whole catalog. Select M8. The old option counts disappear while the
server computes all six alternatives. Three rows match M8, including
two in stainless steel. The URL and the two visible rows stay put.
Apply commits the query. Load all rows restores local previews.

A preview carries only a deployment revision, epoch, serial number and
the proposed filter values. The service validates the exact field set
and values, then calls the same compiled BEAM functions used for the
initial render. The preview uses a separate Wavelet session from stock.
Changing an input cancels the pending proposal. A three-second timeout
restores the Apply prompt. The Chrome test holds the M6 response and
delivers it twice after M8 completes. Neither delivery replaces the
newer counts. It also checks 27 proposals and all 162 option counts
on a page where four of the six rows have never reached the browser.

[LiveChannel.previewSite](../../stdlib/live/channel.rs.wvl) selects
a local calculation only for a current deployment, a usable module
and a complete snapshot. The hook decodes each field once. In this
fixture, distinct part numbers from one to the catalog size establish
that every expected identifier was present. An absent field, malformed
number or part outside the Wavelet filter domain triggers the same
fallback as a partial page. The server renders the expected Wasm SHA-256 from
the trusted paired build manifest. The hook compares the bytes before
compiling. If the module is absent, malformed or from another build,
the service handles the calculation. A test substitutes an executable
with the right signature but a different answer. The digest assumes a
trusted initial document and hook. A disconnected partial view prompts
the user to reconnect. A stale deployment discards stock replies.
This example trusts the rendered snapshot. Row counts alone do not
establish freshness or authenticity.

A response also has to agree with itself. Each screw has one thread,
one material and one length. If M8 is selected, the M8 bucket must
equal the result total. For an unfiltered material axis, the steel and
stainless buckets must add up to that same total. No axis can account
for more parts than the catalog holds. The
[Wavelet rule](../../stdlib/live/channel.rs.wvl) checks each axis before
the hook commits any label. Use this check only for exhaustive,
mutually exclusive values. A product with several descriptive tags can
legitimately occur in several tag buckets. Consistency cannot establish
the truth of the underlying counts.

The [browser checks](../../tests/live/phoenix/browser.cjs) also
remove the connection, repeat a row ID and interrupt the Wasm request.
The [nine laws](../../tests/live/channel.lawspec) and
[nine-target trace](../../tests/live/trace.rs.wvl) include the
boundary between a complete empty catalog and missing data.

## One rule, two executions

[Fastener.fits](../../examples/live/fit.rs.wvl) is ordinary Wavelet.
The [test](../../tests/live/phoenix/check.sh) compiles it with
`wvl web Fastener --checked` and with `wvl build --target beam-lib --entry Fastener.fits`.
There is no second filter implementation in the adapters. Compare
[LiveView's lifecycle](https://hexdocs.pm/phoenix_live_view/Phoenix.LiveView.html),
[client bindings](https://hexdocs.pm/phoenix_live_view/bindings.html)
and [tracking changed assigns](https://hexdocs.pm/phoenix_live_view/assigns-eex.html).
The Elixir fixture owns the initial render, URL patches, synthetic data
and socket. Its hook calls the compiled browser functions. The session module
uses [checked exports](../browser.md#checked-javascript-exports) to
distinguish live cursors from reply addresses. Chrome rejects a cursor,
a structured clone and a raw array where an address is required. The
server calls the compiled Erlang module directly. No Node process evaluates
service requests. The test driver uses Node to control Chrome.

The [placement rule](../../stdlib/live/channel.rs.wvl) takes portability,
local preference, connection and service availability separately. Its
decision is routing advice. The compiler independently checks the
service export and the service selects the allowed function. For
example, the browser cannot supply a function name, a result, or a
different part's identifier to the stock handler. Only the client receives
an offline preference. Secret input, code that needs a grant and effect
handlers never become portable because the caller chose a different route.

[Unison abilities](https://www.unison-lang.org/docs/fundamentals/abilities/)
inspire the distinction between required services and available handlers.
[Remote computation](https://www.unison-lang.org/blog/visualizing-remote/)
and [distributed datasets](https://www.unison-lang.org/articles/distributed-datasets/)
suggest moving a calculation to the data when that reduces communication.
Wavelet can currently place a user-supplied first-order function over
the [common scalar subset](../targets.md) at build time. Its dependencies
must also compile there. No mobile closure transport, shared code store,
distributed type resolution or automatic cost optimizer is implied.
Each module exports one checked entry. Give each calculation its own
output basename. The same LiveView loads `fit`, `alternative` and
`inventory` on one code path. [Alternative.eligible](../../examples/live/alternative.rs.wvl)
changes one dimension of a query while keeping every other dimension.
The server and browser count the accepted rows independently.
[Inventory.available](../../examples/live/inventory.rs.wvl) is only built
for the service. The two private inputs stay there even though the
operation itself is pure.

The build hashes the names and bytes of the public modules in sorted
order. That digest names a single directory for the module graph, so
relative imports point to one deployment. The initial document and new
mounts name the expected digest. A stale hook stops previewing, asks for
a reload, and sends no availability requests. The service also refuses
stale versions. The digest identifies a public build. It conveys no
authority and will change even for an edit that preserves behavior.
This fixture makes no claim to Unison's semantic definition identity.

The [deployment test](../../tests/live/phoenix/browser.cjs) compiles two
equivalent implementations of the facet bound and requires distinct
Wasm digests. It replaces a running VM and both calculation artifacts on
the same origin. The original document drops draft counts and disables
stock lookup. A plain reload link retains the committed filters and part.
Chrome must fetch the new Wasm path before the tab can show local counts
and a fresh stock value. This covers a sequential deployment with the same
page protocol. Mixed-version clusters and protocol migration remain open.

## Passing a return address

In [Milner, Parrow and Walker's π-calculus](https://www.pure.ed.ac.uk/ws/files/16426053/A_Calculus_of_Mobile_Processes_I.pdf),
a name can travel in a message. The following sketch restricts a fresh
reply name r. A broker receives it and passes that same name to a worker.
The worker needs no route back through the broker.

```text
(ν r)( send request ⟨q,r⟩ . r(result) . continue(result)
     | request(x,k) . send work ⟨x,k⟩
     | work(y,j) . send j ⟨evaluate(y)⟩ )
```

The [OTP test](../../tests/live/ports.erl) creates an
[Erlang reply alias](https://www.erlang.org/doc/system/ref_man_processes.html),
delegates it across two processes, monitors completion, and exercises
single-reply delivery, cancellation and selective receive. Revocation
cannot recall a message already in the mailbox. The recipient also
checks the address and version with compiled Wavelet. An alias can be
copied. Proving single ownership of a transferred endpoint is a separate
open task.

[LiveSession](../../stdlib/live/session.rs.wvl) represents a single
dispatcher. Each route has its own pending ticket. A reply must match
the route, connection epoch and serial, advance the model version and
either supply a snapshot or name the exact base. Acceptance consumes the
pending ticket. Supersession, cancellation and disconnect clear earlier
authority to update that display. An epoch changes on reconnect even if
a serial is reused. Exhaustion closes the channel instead of wrapping.
The owner must allocate a fresh generation or a genuinely independent
transport on remount. A serializable ticket provides correlation only.
It carries no authentication and does not make a copied cursor linear.

## Run the checks

```sh
bash tests/targets/beam_library/check.sh /path/to/wvl
bash tests/live/check.sh /path/to/wvl
bash tests/live/phoenix/check.sh /path/to/wvl
```

The first two checks use the Erlang toolchain. The second runs all nine
targets. The third uses Elixir, Hex, rebar3, npm and Chrome. It installs
locked dependencies in a temporary directory and binds to loopback.
The fixture intentionally holds the first reply for the test to release.
The browser compares all 27 filter combinations with an independent
oracle. It checks preview traffic, retained focus, selected rows,
zero results, history, malformed requests, a closed and reconnected
socket, delayed delivery and a previous epoch. A new LiveView process
exercises remount. Recovery from complete host loss is a different test.

## Recovery after losing the service process

The [browser regression](../../tests/live/phoenix/browser.cjs) also kills
the whole BEAM VM with an availability read outstanding. A disconnected
browser still computes preview counts from its complete public snapshot.
It clears the pending result and sends no stock query while offline.

The replacement starts at the same origin with the same public build
and ephemeral LiveView signing configuration. Its private stock starts
with eight reserved units instead of three. Chrome reconnects in the same
document. The selected part and thread come from the committed URL.
The draft material choice is discarded. No private request is replayed.
On an explicit new request, serial 1 is reused in a fresh epoch. A delayed
seven-unit answer from the prior epoch cannot complete the read. The new
VM computes two units and the browser accepts that result.

This tests reconnects across a process replacement for the same build.
Signing-key rotation, live migration of stateful jobs and recovery of
writes need separate protocols. See the outbox tests for the write path.

## Revocable ownership on OTP

The separate [owner test](../../tests/live/actor/actor_test.erl) keeps the
actual reply alias at a supervised service. A worker receives only a fresh
reference for that generation of the endpoint. The
[adapter](../../tests/live/actor/reply_port.erl) compares the calling
process, reference, requester token and monitor with the service state.
It delegates the decision to [Wavelet](../../stdlib/pi/reply.rs.wvl)
compiled directly into the VM. A successful move replaces the reference
and the owner monitor in one serialized transition. Retaining a copy of
the previous reference gives the former owner no further send right.
Only the original requester can cancel. A successful send, cancellation
or observed owner exit closes the operation.

Run `bash tests/live/actor/check.sh /path/to/wvl`. Four quantified laws
check the policy and a changed implementation must fail. The OTP exercise
moves a channel twice, kills the owner, races completion against
cancellation 32 times, kills the service and verifies fresh authority
under [one-for-one supervision](https://www.erlang.org/doc/system/sup_princ.html).
An interrupted client observes service failure through its monitor. A
replacement does not silently inherit or replay requests.

The adapter runs with cooperating OTP processes using gen_server calls.
It assumes the requester and service keep the raw reply alias private.
This is runtime enforcement in one VM. Static linear typing of exchanged
names, isolation from untrusted code in that VM, distributed node failure
and durable cross-host replay need separate work.

## Moving a reply address between workers

Use [ReplyEndpoint](../../stdlib/pi/endpoint.rs.wvl) with the
[Node adapter](../../tests/live/worker/endpoint.mjs) at the worker
boundary. The adapter is a reference host in the source tree. See
[the complete assembly](../../tests/live/worker/check.sh) for where to
place it. A handler receives one endpoint. It can forward it to a
configured successor, reply with one integer, or explicitly abandon it.
Each path consumes that endpoint, including a failed transfer. There is
no method to choose a recipient from untrusted request data.

The live adapter moves the actual MessagePort in the transfer list.
Each synchronous handler invocation gets a fresh local name. Claim and
redemption both require a live invocation. The host retires the name
before attempting the operation and closes an unused port on a trap.
Only the client and workers on this route share the cancellation word.
Cancellation and reserving a send compete for one transition out of the
open state. Winning the reservation does not establish that a client
observed the value. After a crash a client needs to watch for closure or
timeout and use a fresh route. This is an at-most-once reply.

Run `bash tests/live/worker/check.sh /path/to/wvl`. It uses three workers
and a replacement, checks the detached addresses, cancels a suspended
recipient, kills one before dispatch and tries a stale host name. Seven
compile failures cover reuse, loss, storage, exposure and effects.

The callback is synchronous. The static guarantee applies to checked
Wavelet code using this interface. Trusted host code handles suspension
and expiry and has ambient access to Node. There is no cross-VM type
checker. The OTP test above independently checks process and grant
identity at runtime.

## Browser Wasm boundary

The browser computes the primary preview in generated JS and alternative
counts in [a single-export Wasm module](../targets.md#call-a-wavelet-calculation-from-wasm).
Both functions also run on BEAM. The versioned public directory contains
the Wasm bytes and the adapter. Browser tests verify the Wasm request and
compare 162 option counts across the two execution sites against a third
calculation in the test. The JS hook still handles DOM and socket effects.

## Passing a reply between runtimes

Run `bash tests/live/bridge/check.sh /absolute/path/to/wvl` with Node 26
and OTP. The [driver](../../tests/live/bridge/bridge_test.erl) sends
the public fastener query and two other scalar calculations to a separate
local Node service. A calculation process has no file, network or
reply authority. Its answer remains provisional until the bridge commits.

1. The client opens a reply alias in OTP. Moving the right to the
   [port owner](../../tests/live/bridge/bridge.erl) replaces its key.
   The client keeps the cancellation key. The local adapter checks the
   controller process and its fresh handle on each command.
2. The owner sends a request over a private
   [Erlang port](https://www.erlang.org/doc/system/ports.html).
   The transmitted data has no address or reusable key. A fresh opening
   number disambiguates restarts. A strictly increasing serial identifies
   a request within that opening.
3. The [same window policy](../../stdlib/pi/link.rs.wvl) runs as an Erlang module
   and as import-free Wasm. Each side measures its own deadline. A peer
   cannot set the local tick. The Node host creates a one-use return
   channel for each admission. [ReplyDelivery](../../stdlib/pi/deliver.rs.wvl)
   consumes that endpoint to send the calculated scalar. A cancellation
   retires capacity. A successor waits for the previous process to close.
4. The OTP owner checks the reply against the current connection and
   request. The alias service checks ownership, the rotated key and its
   local deadline at delivery. Cancelling at that service suppresses an
   answer even when the port owner was suspended. Losing either the port
   owner or Node reports failure through the owner monitor.

The deployer registers a fixed set of manifests with
[`calculationSet`](../../tools/targets/scalar.mjs) before opening the
connection. Registration checks each Wasm digest, signature and export
against those trusted records. A caller names one of those calculations
by digest. It cannot choose a path, URL, signature or body. This is the
Unison-inspired part of placement. A digest names compiled code for a
given ABI. It grants no authority on its own.

| Field | Representation |
| --- | --- |
| Frame size | Two bytes, unsigned big-endian |
| Command or reply | One byte |
| Opening and serial | Two signed 64-bit big-endian words |
| Budget or answer | One signed 64-bit word |
| Open only | 32 digest bytes, a result tag and 0–255 tagged arguments |
| Successful answer only | A result tag after the signed answer word |

A control occupies 25 bytes before framing. A successful answer occupies
26. Each argument has a one-byte type tag before a signed 64-bit word.
The tags are 0 for Int, 1 for Bool and 2 for Char. Both endpoints use
[ReplyLink.typed](../../stdlib/pi/link.rs.wvl) to compare the incoming
tag with a local expectation and check its value. The deployer supplies
the full argument signature. Each Erlang slot retains the expected
result until collection. The owner delivers an integer, a Boolean atom
or exactly one Unicode scalar encoded in UTF-8. The older untagged
protocol and this protocol require separate connections.

An unknown digest, extra argument or invalid scalar consumes no slot or
serial. A calculation failure after admission cannot commit a reply.
The [tests](../../tests/live/bridge/check.sh) use a Boolean fastener
filter, an integer scaling operation and a Unicode character choice.
The last two run concurrently and return in reverse order. Their answers
must equal the paired BEAM functions. Thirteen laws cover scalar boundaries,
pending replies and the deadline. Fifteen incorrect policies must fail.
Two more tests corrupt a valid answer after admission. Returning an Int
in place of a Bool or tagging 2 as a Bool closes the owner without
delivery. A NUL character and integer zero remain distinct on return.

One port can have multiple calculations in flight. The default is one.
`bridge:start(2)` admits two, with a configured maximum of eight.
Control messages on the pipe are serialized. A serial has to exceed
the last admission before the port can reserve an unused slot.
Completions and cancellations look up that specific serial, so finishing
the second job first cannot retire the first. The OTP owner holds a
separate alias service and rotated key per live job. Only the calculation
inputs and the protocol fields cross the pipe.

The two-slot check opens two jobs, rejects a third, commits the second,
reuses capacity and revokes an older right. It also checks that a timed-out
job cannot consume a neighbor's answer and that killing the owner closes
both outstanding rights. The Node host joins cancelled workers before
reusing capacity.

Use `bridge:call(B,{poll,Serial})` to check a result without waiting for
its calculation. Command 2 returns status 4 with an empty payload word
only if the address is still valid and the result has yet to settle.
Both Wasm and BEAM run [the same decision](../../stdlib/pi/link.rs.wvl).
The controller retains its rotated key on `pending`. A terminal collection
uses the key once, and an expired or revoked result cannot arrive later.
The existing `collect` convenience retries from the calling process.
Control frames still use a private serialized pipe. Starting or cancelling
a worker can require a join.

The [stalled worker test](../../tests/live/bridge/bridge_test.erl) holds
the first calculation's answer until cancellation. The controller polls,
receives 42 from the second job, polls again and revokes the first right.
A third call then succeeds. The test imposes the ordering directly so a
fast first computation cannot mask a blocked control loop.

Peer identity relies on the local inherited pipe and trusted OTP and Node
adapters. Opening and serial numbers serve ordering only. This evidence
covers local pipes with one and two outstanding calls. Network peer
authentication, arbitrary remote code, and exactly-once external effects
are outside this profile.
