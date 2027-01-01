# Combined feature review

The columns distinguish influences, tested Wavelet behavior and the
next missing contract. Sources identify relevant comparisons. A row
does not assert that every named language has identical semantics.
A passing test covers only the named surface. Every family stays open
until its remaining contract has separate evidence.

The [inventory](inventory.tsv) retains all 7,549 source entries for review.
Each entry depends on its pinned source revision. The inventory is
broader than this list of shared behaviors. An unexamined entry gets
no implementation credit. See [source scope](README.md) and
[the full dependency graph](../frontier.json).

Each row depends on the named tasks. A check mark means the
prerequisite has evidence for its stated scope. A circle means the
prerequisite remains open. Regenerate with
`python3 tools/parity/features.py --write`.

| Feature | Reference languages | Dependencies | Wavelet evidence | Remaining acceptance test |
| --- | --- | --- | --- | --- |
| Value semantics, expression order and traps | BloodLang, Rattle, Go, Erlang/OTP, Lean 4, Idris 2, Unison | ✓ pair, ✓ nativeArgs, ✓ framePages | [Strict call order and multi-page native stack frames](../../../tests/targets/stack.sh) | Compare errors and source locations on every runtime for all supported operators. |
| Closures, effects and capture | BloodLang, Rattle, Idris 2, Unison, Go | ✓ dynamic | [Computed grants and invalidation](../../../tests/resources/callbacks/check.sh) | Exercise recursive factories, escaping closures and suspended calls across hosts. |
| Algebraic types, options and pattern matching | Lean 4, Idris 2, Unison, Erlang/OTP, Rattle | ✓ record | [Restricted records and case analysis](../../../tests/resources/portable/check.sh) | Require exhaustiveness diagnostics and nested destructuring on all targets. |
| Generic functions, type classes and interfaces | Idris 2, Lean 4, Go, Go+/XGo, Rattle | ○ types | Open | Check inferred constraints, ambiguity, separate compilation and specialization. |
| Higher kinds and type-level functions | Idris 2, Lean 4 | ○ generalProof | Open | Check dependency-preserving elaboration and normalization with negative examples. |
| Lifetimes and exclusivity | BloodLang, Rattle | ✓ identity, ✓ borrow | [Aliasing and borrow denials](../../../tests/resources/aliases/check.sh) | Test disjoint subpaths, expiry at suspension, pinning and unsafe escapes. |
| Linear and affine ownership | Idris 2, BloodLang, Rattle | ✓ slots, ✓ scope | [One-use receipts and tasks](../../../tests/resources/portable/check.sh) | Prove that all branch exits discharge required services exactly once. |
| Flow after transfer, revoke and failure | BloodLang, Rattle, Idris 2 | ✓ flow, ✓ returns | [Origin checks at return](../../../tests/resources/returns/check.sh) | Reject stale identities across arbitrary user types and interprocedural joins. |
| Capability requirements and handlers | BloodLang, Unison, Idris 2, Rattle | ✓ hostGrants, ✓ grantReads, ✓ sourceReview | [Grant routing at execution](../../../tests/resources/identity/check.sh) | Replace file, clock and network handlers under the same contract without ambient authority. |
| Refined domains and dependent fields | Lean 4, Idris 2 | ✓ enforceDomain, ✓ hegelDomain | [Nested ordered intervals](../../../tests/property/guards.sh) | Translate arbitrary supported constraints to constructive generators and compare rejection semantics. |
| Indexed collections and dependent elimination | Idris 2, Lean 4 | ✓ vectorLength, ✓ readClaims, ✓ conditionalIndex, ✓ proofTargets | [Indexed choice, read, update and prefix replay](../../../tests/verify/vector_values.sh) | Generalize ordered bounds and run vector signatures beyond JS. |
| Totality, induction and equality | Idris 2, Lean 4 | ✓ induction, ✓ kernelClaims, ✓ parserProducts | [Independent term checking](../../../tests/verify/kernel.sh) | Reject nontermination through mutually recursive definitions and support general indexed induction. |
| Proof replay and trusted boundaries | Lean 4, Idris 2, Rattle | ✓ proofViews, ✓ kernelCommand | [Kernel replay on checked snapshots in seven views](../../../tests/host/verify.sh) | Bind proofs to packaged source, compiler and target behavior including foreign calls. |
| Automation, tactics, metaprogramming | Lean 4, Idris 2, Erlang/OTP, Rattle, Go+/XGo | ✓ kernelClaims | Open | Replay elaborated terms independently and reject unsafe expansion or untrusted assumptions. |
| Property generation, shrinking and replay | BloodLang, Go, Go+/XGo, Erlang/OTP, Unison | ✓ hegelDomain, ✓ hegelWord, ✓ nativeCollections | [Hegel failure identity and replay](../../../tests/property/check.sh) | Shrink stateful command traces under legal transitions and preserve failure identity. |
| Native property runners | Go, Go+/XGo, Rattle, Erlang/OTP | ✓ nativeScalar, ✓ nativeProducts, ✓ nativeNested, ✓ nestedGuard, ✓ nativeArguments, ○ nativeRecords | [Native Hegel with nested Int32 records on five runtimes](../../../tests/property/native.sh) | Exercise mixed nested domains, multiple laws and typed opaque handles on native runners. |
| Source views, formatting and comments | Go, Go+/XGo, Lean 4, Idris 2, Erlang/OTP, Unison | ✓ specPairs, ✓ wvlPairs, ✓ projectViews | [Syntax matrices](../../../tests/conformance/accept.sh) | Check all unported grammar forms, documentation stability and project collisions. |
| Modules, names and packages | Go, Go+/XGo, Idris 2, Lean 4, Erlang/OTP, BloodLang, Unison | ✓ modules | [Multi-unit specification tests](../../../tests/property/check.sh) | Check independent builds, incompatible versions, name collisions and incremental replacement. |
| Content-addressed definitions and code distribution | Unison, Erlang/OTP | ✓ placement, ✓ liveVersion, ✓ liveBundle, ✓ liveClosure, ✓ digestJobs | [Content-addressed browser releases and named BEAM exports](../../../tests/live/phoenix/check.sh) | Qualify cross-VM upgrades and source identity across public renaming or compiler releases. |
| Host imports, native FFI and ports | Go, Go+/XGo, Idris 2, Erlang/OTP, Unison, BloodLang, Rattle | ✓ beamLibrary, ✓ wasmLibrary | [Checked OTP and Wasm scalar exports](../../../tests/targets/beam_library/check.sh) | Check library ownership and encoding across C, shared objects, managed hosts and package imports. |
| Compiler bootstrap and runtime trust | Rattle, Go, Lean 4, Idris 2 | ✓ publish12, ✓ seedGuard, ○ host | [Rebuild and package procedure](../../../docs/release.md) | Qualify clean builds and independently audit the host dependency chain. |
| Executable generation and distribution | Go, Erlang/OTP, Go+/XGo, Lean 4 | ✓ nativeArgs, ○ hardware | [Saved artifact tests](../../../tests/targets/artifacts.sh) | Qualify signed packages and reproduce results on physical target machines. |
| Diagnostics, tracing and profiling | BloodLang, Erlang/OTP, Go, Lean 4 | ○ sdk | Open | Link source spans to runtime failures, profiles and structured traces. |
| Machine integers and bit operations | Go, Rattle, BloodLang, Lean 4, Unison | ✓ portableBits | [27 GoBits signatures and checked scalar execution](../../../tests/library/math/bits.lawspec) | Exercise overflow and wide operations at smaller widths. |
| Floating point and arbitrary precision | Go, Go+/XGo, Lean 4, BloodLang, Unison | ✓ textFloat, ○ sdk | [Bounded binary64 parser and exact rounding checks](../../../tests/library/text/float.lawspec) | Qualify arithmetic, ratios and big integers against independent oracles. |
| Text, Unicode and case folding | Go, Go+/XGo, Unison, Lean 4, Rattle, BloodLang | ✓ textSearch, ✓ textReplace | [Scalar and byte offsets, simple folding](../../../tests/library/check.sh) | Check Unicode version changes, malformed byte input and locale boundaries. |
| Quoting, number parsing and display | Go, Go+/XGo, BloodLang, Rattle | ✓ textNumbers | [Literal and conversion comparisons](../../../tests/library/text/unquote.lawspec) | Check float round trips, arbitrary byte strings and format directives. |
| Sequences, slices and iteration | Go, Go+/XGo, Rattle, Lean 4, Idris 2, Unison | ✓ vectorValue, ✓ textSlice | [Immutable slice views on JS](../../../tests/library/text/slice.lawspec) | Qualify capacity, slicing, laziness and iteration order across backends. |
| Maps, sets, heaps and queues | Go, Erlang/OTP, Unison, Lean 4, Idris 2, Rattle, BloodLang | ○ sdk, ✓ localStamps | [Immutable local map snapshots](../../../tests/resources/portable/stamps.rs.wvl) | Check collision handling, ordering, persistence, complexity and memory bounds. |
| Sorting, comparison and search | Go, Lean 4, Rattle, BloodLang, Unison | ✓ prefixSearch, ✓ textOrder | [Receipt search and stable text ordering](../../../tests/library/text/order.lawspec) | Check general sorting stability, predicates and ordered queries against an oracle. |
| Binary formats, JSON and URL encoding | Go, Go+/XGo, Erlang/OTP, Lean 4, Unison, BloodLang | ✓ textSearch, ✓ varintWire, ✓ archiveWire, ✓ digitReplay, ✓ urlRoutes | [Varint words and buffers, streaming JSON and URL component tests](../../../tests/conformance/library.lawspec) | Check full parser errors, streaming boundaries and cross-implementation round trips. |
| Regular expressions, parser combinators and templates | Go, Go+/XGo, Idris 2, Lean 4, Erlang/OTP | ✓ modules | [Structured LawSpec parser](../../../stdlib/lawspec/structured/program.rs.wvl) | Expose general parser APIs and differential tests for matching and template escaping. |
| Paths and file semantics | Go, Rattle, BloodLang, Idris 2, Unison | ✓ contention | [Slash paths and valid names](../../../tests/library/path/slash.lawspec) | Verify platform-specific paths, archives, metadata, symbolic links and scoped directory operations. |
| Streams, buffers and encodings | Go, BloodLang, Rattle, Idris 2, Unison, Erlang/OTP | ✓ grantReads, ✓ csvRecords | [Read grants and UTF-8 delimited record offsets](../../../tests/library/encoding/csv.lawspec) | Exercise partial reads and writes, backpressure, bounded buffering and cancellation. |
| Time, deadlines and scheduling | Go, Erlang/OTP, Rattle, Lean 4, Unison, BloodLang | ✓ timeout | [Deadline and worker races](../../../tests/resources/deadlines/check.sh) | Compare monotonic and civil time, timers, timezone changes and cancellation guarantees. |
| Random choices and deterministic tests | Go, BloodLang, Lean 4, Unison | ✓ filters | [LawSpec campaigns](../../../stdlib/lawspec/property.rs.wvl) | Check generator distributions, seeded streams and splitting across workers. |
| Processes, channels and name passing | Erlang/OTP, Go, Unison, Idris 2, BloodLang | ✓ ports, ✓ actorRuntime, ✓ staticPorts, ✓ distributedPorts, ✓ replyWindow | [One-use transfer and revocation across a local OTP and Node pipe](../../../tests/live/bridge/check.sh) | Check independent authenticated hosts and multiple concurrent requests. |
| Supervision, failure and restart | Erlang/OTP, Go, Unison, BloodLang | ✓ supervisor, ✓ senderRestart | [Real producer and sender crashes](../../../tests/resources/outbox/check.sh) | Test whole-service loss, automatic resume and bounded restart policies. |
| Synchronization, queues and contention | Rattle, Go, Erlang/OTP, Lean 4, Unison, BloodLang | ✓ workerPool, ✓ workerCancel, ✓ workerIsolation | [Cancellation, drain and restricted Wasm processes](../../../tests/resources/queue/check.sh) | Check fairness, deadlock and isolation across long-running processes. |
| Pools, transactions and durable messaging | Go, Erlang/OTP, BloodLang | ✓ txn, ✓ producerReplay, ✓ checkpointFloor, ✓ receiptBusy, ✓ queueEvent, ○ fullpool | [Journal replay and durable fair rotation](../../../tests/resources/outbox/resume.mjs) | Recover a failed host and stale journal backups under authenticated ownership. |
| Networking and service protocols | Go, Erlang/OTP, Lean 4, Idris 2, BloodLang, Unison, Rattle | ○ ioCoverage, ✓ urlRoutes | [HTTP route selection, escaped paths and SQLite profiles](../../../docs/node.md) | Check cancellation, stream ownership, bounded latency and typed service errors. |
| Web UI, partial updates and calculation location | Unison, Erlang/OTP, BloodLang, Go+/XGo | ✓ live, ✓ catalog, ✓ liveBundle, ✓ partialPreview, ✓ liveRestart, ✓ liveReplace | [Phoenix LiveView with Wavelet on both sides](../../../tests/live/phoenix/browser.cjs) | Check mixed-version clusters, protocol upgrades, durable writes and stateful job migration. |
| Command-line tools, process execution and environment | Go, Go+/XGo, Erlang/OTP, Rattle, BloodLang, Idris 2, Unison | ○ host, ✓ sourceReview, ✓ explicitReference | [CLI, explicit delegation, effects and source conversion checks](../../../tests/convert/check.sh) | Enforce explicit process grants, environment access and exit semantics on each host. |
| Logging, metrics and operations | Erlang/OTP, BloodLang, Go | ○ sdk | Open | Test redaction, structured sinks, cancellation and reliable bounded delivery. |
| Compression, images and archives | Go, BloodLang, Erlang/OTP | ○ sdk | Open | Validate existing codec bindings with round trips, resource limits and malformed inputs. |
| Transport security and credential providers | Go, Erlang/OTP, Unison, BloodLang | ○ ioCoverage | Open | Verify established library integrations with test credentials, certificate validation and capability-scoped access. |
| Reflection, dynamic values and runtime type identity | Go, Lean 4, Unison, Rattle | ○ types | Open | Reject mismatched descriptors at typed dynamic boundaries without unsafe casts. |
| Editors, language servers and documentation | Lean 4, Idris 2, Erlang/OTP, Go, Go+/XGo, Unison | ○ views | Open | Check navigation, completions and actionable errors against source views and package metadata. |
