# Combined feature review

The columns distinguish influences, tested Wavelet behavior and the
next missing contract. Sources identify relevant comparisons. A row
does not assert that every named language has identical semantics.
A passing test covers only the named surface. Every family stays open
until its remaining contract has separate evidence.

The [inventory](inventory.tsv) retains all 7,869 source entries for review.
Each entry depends on its pinned source revision. The inventory is
broader than this list of shared behaviors. An unexamined entry gets
no implementation credit. See [source scope](README.md) and
[the full dependency graph](../frontier.json).

## Scope by reference

Follow each link to the source revision. The first three counts
describe entries in the inventory. Different repositories organize
their documentation and libraries differently. The final count
shows how many shared feature families cite that reference. A
family can cite several languages. None of these counts measures
implementation completeness.

| Pinned reference | Language entries | Library entries | Methods | Families |
| --- | ---: | ---: | ---: | ---: |
| [BloodLang](https://github.com/anomalyco/blood/tree/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b) | 18 | 392 | 0 | 33 |
| [Rattle](https://github.com/anthropics/rattle/tree/3237c1496bb7566637d2bacf51c67d8c984d4e56) | 4 | 812 | 0 | 28 |
| [Idris 2](https://github.com/idris-lang/Idris2/tree/8a3ddca5853fd8b7dadbb504eec6d277fef1dc31) | 42 | 273 | 0 | 29 |
| [Lean 4](https://github.com/leanprover/lean4/tree/0360e8e4725ef0b44c469bdcc0ae0703706a0927) | 17 | 2,709 | 0 | 31 |
| [Unison](https://github.com/unisonweb/unison/tree/eb79dddcaf5c3902c6ab872d43323fe4c5213876) | 145 | 1,267 | 0 | 35 |
| [Erlang/OTP](https://github.com/erlang/otp/tree/550d7b7898706c7822362c42e7b93120c1d1f29a) | 20 | 1,268 | 0 | 29 |
| [Elixir](https://github.com/elixir-lang/elixir/tree/b884ab34b9d188fd3b7dbe20d6d935fc1097c083) | 46 | 250 | 0 | 13 |
| [Wing](https://github.com/winglang/wing/tree/bedcb175ec26bff18ce80ce3f11221bd6f6da43f) | 11 | 13 | 0 | 3 |
| [Go](https://github.com/golang/go/tree/c19862e5f8415b4f24b189d065ed739517c548ba) | 158 | 176 | 0 | 36 |
| [Go+/XGo](https://github.com/goplus/xgo/tree/80e3d6a1446e7d7715b4aa66e08684463747df8b) | 110 | 82 | 56 | 19 |

## Combined behavior and acceptance criteria

Each row depends on the named tasks. A check mark means the
prerequisite has evidence for its stated scope. A circle means the
prerequisite remains open. Regenerate with
`python3 tools/parity/features.py --write`.

| Feature | Reference languages | Dependencies | Wavelet evidence | Remaining acceptance test |
| --- | --- | --- | --- | --- |
| Value semantics, expression order and traps | BloodLang, Rattle, Go, Erlang/OTP, Lean 4, Idris 2, Unison | ✓ pair, ✓ nativeArgs, ✓ signedMinimum, ✓ framePages | [Strict call order and multi-page native stack frames](../../../tests/targets/stack.sh) | Compare errors and source locations on every runtime for all supported operators. |
| Closures, effects and capture | BloodLang, Rattle, Idris 2, Unison, Go | ✓ dynamic | [Computed grants and invalidation](../../../tests/resources/callbacks/check.sh) | Exercise recursive factories, escaping closures and suspended calls across hosts. |
| Algebraic types, options and pattern matching | Lean 4, Idris 2, Unison, Erlang/OTP, Rattle, Elixir | ✓ record | [Restricted records and case analysis](../../../tests/resources/portable/check.sh) | Require exhaustiveness diagnostics and nested destructuring on all targets. |
| Generic functions, type classes and interfaces | Idris 2, Lean 4, Go, Go+/XGo, Rattle | ✓ scalarFamilies, ✓ scalarInference, ✓ scalarAxes, ✓ genericText, ✓ genericFunctions | [Inferred scalar calls across modules and flat files](../../../tests/targets/scalars.sh) | Check inferred constraints, ambiguity, separate compilation and specialization. |
| Higher kinds and type-level functions | Idris 2, Lean 4 | ✓ generalProof | Open | Check dependency-preserving elaboration and normalization with negative examples. |
| Lifetimes and exclusivity | BloodLang, Rattle | ✓ identity, ✓ borrow, ✓ pageLifetime, ✓ glClaim, ✓ frameOwner | [Aliasing and borrow denials](../../../tests/resources/aliases/check.sh) | Test disjoint subpaths, expiry at suspension, pinning and unsafe escapes. |
| Linear and affine ownership | Idris 2, BloodLang, Rattle | ✓ slots, ✓ scope, ○ idrisQuantities | [One-use receipts and tasks](../../../tests/resources/portable/check.sh) | Prove that all branch exits discharge required services exactly once. |
| Flow after transfer, revoke and failure | BloodLang, Rattle, Idris 2 | ✓ flow, ✓ returns | [Origin checks at return](../../../tests/resources/returns/check.sh) | Reject stale identities across arbitrary user types and interprocedural joins. |
| Capability requirements and handlers | BloodLang, Unison, Idris 2, Rattle | ✓ hostGrants, ✓ pureHandlers, ✓ grantReads, ✓ sourceReview, ○ bloodEffects | [Grant routing at execution](../../../tests/resources/identity/check.sh) | Replace file, clock and network handlers under the same contract without ambient authority. |
| Refined domains and dependent fields | Lean 4, Idris 2 | ✓ enforceDomain, ✓ hegelDomain, ✓ dependentDraw, ✓ listExtent, ✓ drawSpelling | [Nested ordered intervals](../../../tests/property/guards.sh) | Translate arbitrary supported constraints to constructive generators and compare rejection semantics. |
| Indexed collections and dependent elimination | Idris 2, Lean 4 | ✓ vectorLength, ✓ readClaims, ✓ conditionalIndex, ✓ proofTargets | [Indexed choice, read, update and prefix replay](../../../tests/verify/vector_values.sh) | Generalize ordered bounds and run vector signatures beyond JS. |
| Totality, induction and equality | Idris 2, Lean 4 | ✓ induction, ✓ kernelClaims, ✓ parserProducts, ✓ rattleRefinement | [Independent term checking](../../../tests/verify/kernel.sh) | Reject nontermination through mutually recursive definitions and support general indexed induction. |
| Proof replay and trusted boundaries | Lean 4, Idris 2, Rattle | ✓ proofViews, ✓ kernelCommand, ✓ importedProofCLI, ✓ splitLength, ✓ pairedReads, ✓ listEquality, ✓ predicateReads, ✓ memberReads, ✓ signedAffine, ✓ affineEvidence, ✓ tableRead, ✓ prefixProof, ✓ prefixCaller, ✓ proofNames, ✓ finiteHelperChain, ✓ kernelHelperChain, ✓ seedBoolReplay, ✓ leanEvidence | [Kernel replay on checked snapshots in seven views](../../../tests/host/verify.sh) | Bind proofs to packaged source, compiler and target behavior including foreign calls. |
| Automation, tactics, metaprogramming | Lean 4, Idris 2, Erlang/OTP, Rattle, Go+/XGo, Elixir | ✓ kernelClaims | Open | Replay elaborated terms independently and reject unsafe expansion or untrusted assumptions. |
| Property generation, shrinking and replay | BloodLang, Go, Go+/XGo, Erlang/OTP, Unison | ✓ hegelDomain, ✓ hegelWord, ✓ harnessRanges, ✓ weightedInput, ✓ boundLists, ✓ innerForAll, ✓ nativeCollections, ✓ pairedLists, ✓ closedAlgebra, ✓ exactAlgebra, ✓ booleanAlgebraAudit | [Hegel failure identity and replay](../../../tests/property/check.sh) | Shrink stateful command traces under legal transitions and preserve failure identity. |
| Native property runners | Go, Go+/XGo, Rattle, Erlang/OTP | ✓ nativeScalar, ✓ nativeProducts, ✓ nativeNested, ✓ nestedGuard, ✓ nativeArguments, ✓ nativeBatch, ✓ nativeRanges, ✓ nativeSequences, ✓ nativeRecords | [Multiple structured Hegel laws and selected replay on five runtimes](../../../tests/property/direct/suite.sh) | Support nested opaque fields and multiple observers. Preserve replay and type identity across foreign calls. |
| Source views, formatting and comments | Go, Go+/XGo, Lean 4, Idris 2, Erlang/OTP, Unison, Elixir | ✓ specPairs, ✓ wvlPairs, ✓ projectViews | [Syntax matrices](../../../tests/conformance/accept.sh) | Check all unported grammar forms, documentation stability and project collisions. |
| Modules, names and packages | Go, Go+/XGo, Idris 2, Lean 4, Erlang/OTP, BloodLang, Unison, Elixir | ✓ modules | [Multi-unit specification tests](../../../tests/property/check.sh) | Check independent builds, incompatible versions, name collisions and incremental replacement. |
| Content-addressed definitions and code distribution | Unison, Erlang/OTP, Elixir | ✓ placement, ✓ liveVersion, ✓ liveBundle, ✓ liveClosure, ✓ digestJobs, ✓ unisonPlacement | [Content-addressed browser releases and named BEAM exports](../../../tests/live/phoenix/check.sh) | Qualify cross-VM upgrades and source identity across public renaming or compiler releases. |
| Host imports, native FFI and ports | Go, Go+/XGo, Idris 2, Erlang/OTP, Unison, BloodLang, Rattle, Elixir | ✓ beamLibrary, ✓ wasmLibrary, ✓ goStrings, ✓ goRunes | [OTP and Wasm scalar exports plus 90 Go bindings](../../../tests/targets/beam_library/check.sh) | Check library ownership and encoding across C, shared objects, managed hosts and package imports. |
| Compiler bootstrap and runtime trust | Rattle, Go, Lean 4, Idris 2 | ✓ publish12, ✓ seedGuard, ○ host | [Rebuild and package procedure](../../../docs/release.md) | Qualify clean builds and independently audit the host dependency chain. |
| Executable generation and distribution | Go, Erlang/OTP, Go+/XGo, Lean 4 | ✓ nativeArgs, ○ hardware | [Saved artifact tests](../../../tests/targets/artifacts.sh) | Qualify signed packages and reproduce results on physical target machines. |
| Diagnostics, tracing and profiling | BloodLang, Erlang/OTP, Go, Lean 4 | ○ sdk | Open | Link source spans to runtime failures, profiles and structured traces. |
| Machine integers and bit operations | Go, Go+/XGo, Rattle, BloodLang, Lean 4, Unison | ✓ portableBits, ✓ widePcg | [27 GoBits signatures and checked scalar execution](../../../tests/library/math/bits.lawspec) | Exercise overflow and wide operations at smaller widths. |
| Floating point and arbitrary precision | Go, Go+/XGo, Lean 4, BloodLang, Unison | ✓ textFloat, ○ sdk | [Bounded binary64 parser and exact rounding checks](../../../tests/library/text/float.lawspec) | Qualify arithmetic, ratios and big integers against independent oracles. |
| Text, Unicode and case folding | Go, Go+/XGo, Unison, Lean 4, Rattle, BloodLang | ✓ textSearch, ✓ textReplace | [Scalar and byte offsets, simple folding](../../../tests/library/check.sh) | Check Unicode version changes, malformed byte input and locale boundaries. |
| Quoting, number parsing and display | Go, Go+/XGo, BloodLang, Rattle | ✓ textNumbers | [Literal and conversion comparisons](../../../tests/library/text/unquote.lawspec) | Check float round trips, arbitrary byte strings and format directives. |
| Sequences, slices and iteration | Go, Go+/XGo, Rattle, Lean 4, Idris 2, Unison | ✓ vectorValue, ✓ textSlice | [Immutable slice views on JS](../../../tests/library/text/slice.lawspec) | Qualify capacity, slicing, laziness and iteration order across backends. |
| Maps, sets, heaps and queues | Go, Erlang/OTP, Unison, Lean 4, Idris 2, Rattle, BloodLang | ○ sdk, ✓ localStamps | [Immutable local map snapshots](../../../tests/resources/portable/stamps.rs.wvl) | Check collision handling, ordering, persistence, complexity and memory bounds. |
| Sorting, comparison and search | Go, Lean 4, Rattle, BloodLang, Unison | ✓ prefixSearch, ✓ textOrder, ✓ signedOrder, ✓ stableChunks, ✓ textPipeline | [Receipt search and stable text ordering](../../../tests/library/text/order.lawspec) | Check general sorting stability, predicates and ordered queries against an oracle. |
| Binary formats, JSON and URL encoding | Go, Go+/XGo, Erlang/OTP, Lean 4, Unison, BloodLang | ✓ textSearch, ✓ varintWire, ✓ archiveWire, ✓ gzipWrite, ✓ tarWrite, ✓ adjacentJSON, ✓ grantedJSON, ✓ objectMembers, ✓ digitReplay, ✓ decoderResult, ✓ guardedQuotient, ✓ byteWindow, ✓ byteAccess, ✓ byteRadix, ✓ byteDecode, ✓ binaryPut, ✓ urlRoutes | [Varint words and buffers, streaming JSON and URL component tests](../../../tests/conformance/library.lawspec) | Check full parser errors, streaming boundaries and cross-implementation round trips. |
| Regular expressions, parser combinators and templates | Go, Go+/XGo, Idris 2, Lean 4, Erlang/OTP | ✓ modules | [Structured LawSpec parser](../../../stdlib/lawspec/structured/program.rs.wvl) | Expose general parser APIs and differential tests for matching and template escaping. |
| Paths and file semantics | Go, Rattle, BloodLang, Idris 2, Unison | ✓ contention | [Slash paths and valid names](../../../tests/library/path/slash.lawspec) | Verify platform-specific paths, archives, metadata, symbolic links and scoped directory operations. |
| Streams, buffers and encodings | Go, BloodLang, Rattle, Idris 2, Unison, Erlang/OTP | ✓ grantReads, ✓ csvRecords | [Read grants and UTF-8 delimited record offsets](../../../tests/library/encoding/csv.lawspec) | Exercise partial reads and writes, backpressure, bounded buffering and cancellation. |
| Time, deadlines and scheduling | Go, Erlang/OTP, Rattle, Lean 4, Unison, BloodLang | ✓ timeout, ✓ durationValue, ✓ durationText, ✓ calendarDays, ✓ auditTime | [Signed nanosecond durations, deadlines and worker races](../../../tests/resources/deadlines/check.sh) | Compare monotonic and civil time, timers, timezone changes and cancellation guarantees. |
| Random choices and deterministic tests | Go, BloodLang, Lean 4, Unison | ✓ filters, ✓ pcgStream, ✓ pcgCheckpoint | [LawSpec campaigns and deterministic PCG partitions](../../../stdlib/lawspec/property.rs.wvl) | Check generator distributions, seeded streams and splitting across workers. |
| Processes, channels and name passing | Erlang/OTP, Go, Unison, Idris 2, BloodLang, Elixir | ✓ ports, ✓ actorRuntime, ✓ staticPorts, ✓ distributedPorts, ✓ replyWindow, ✓ replyPoll, ✓ otpElixir, ✓ piCore | [One-use transfer and revocation across a local OTP and Node pipe](../../../tests/live/bridge/check.sh) | Check independent authenticated hosts and multiple concurrent requests. |
| Supervision, failure and restart | Erlang/OTP, Go, Unison, BloodLang, Elixir | ✓ supervisor, ✓ senderRestart, ✓ otpElixir | [Real producer and sender crashes](../../../tests/resources/outbox/check.sh) | Test whole-service loss, automatic resume and bounded restart policies. |
| Synchronization, queues and contention | Rattle, Go, Erlang/OTP, Lean 4, Unison, BloodLang, Elixir | ✓ workerPool, ✓ workerCancel, ✓ workerIsolation | [Cancellation, drain and restricted Wasm processes](../../../tests/resources/queue/check.sh) | Check fairness, deadlock and isolation across long-running processes. |
| Pools, transactions and durable messaging | Go, Erlang/OTP, BloodLang | ✓ txn, ✓ producerReplay, ✓ checkpointFloor, ✓ receiptBusy, ✓ queueEvent, ✓ slotSearch, ✓ poolAdmission, ✓ poolShutdown, ✓ receiptCompletion, ✓ poolWorker, ✓ queueCompaction, ✓ queuedPair, ✓ queueObserver, ✓ queueSchedule, ✓ poolObserver, ✓ liveQueueOriginal, ✓ realTask, ✓ poolExhaustion, ✓ incarnation, ✓ deliveryFrame, ✓ nullableScan, ✓ sqlitePage, ✓ fullpool | [Journal replay and durable fair rotation](../../../tests/resources/outbox/resume.mjs) | Recover a failed host and stale journal backups under authenticated ownership. |
| Networking and service protocols | Go, Erlang/OTP, Lean 4, Idris 2, BloodLang, Unison, Rattle | ○ ioCoverage, ✓ urlRoutes, ✓ problemReplies, ✓ problemRead, ✓ schemaRead, ✓ acceptValue | [HTTP route selection, escaped paths and SQLite profiles](../../../docs/node.md) | Check cancellation, stream ownership, bounded latency and typed service errors. |
| Web UI, partial updates and calculation location | Unison, Erlang/OTP, BloodLang, Go+/XGo, Elixir | ✓ live, ✓ catalog, ✓ liveBundle, ✓ partialPreview, ✓ remotePreview, ✓ partitionPreview, ✓ liveRestart, ✓ liveReplace, ✓ otpElixir | [Phoenix LiveView with Wavelet on both sides](../../../tests/live/phoenix/browser.cjs) | Check mixed-version clusters, protocol upgrades, durable writes and stateful job migration. |
| Command-line tools, process execution and environment | Go, Go+/XGo, Erlang/OTP, Rattle, BloodLang, Idris 2, Unison, Elixir | ○ host, ✓ sourceReview, ✓ explicitReference, ✓ typedArguments | [Typed CLI arguments, explicit delegation, effects and source conversion checks](../../../tests/convert/check.sh) | Enforce explicit process grants, environment access and exit semantics on each host. |
| Logging, metrics and operations | Erlang/OTP, BloodLang, Go | ○ sdk, ✓ grantLog | [Redacted logging and cancellation over a writer grant](../../../tests/library/log/grant/check.sh) | Exercise concurrent sinks, metrics, overload and durable bounded delivery. |
| Compression, images and archives | Go, BloodLang, Erlang/OTP | ○ sdk, ✓ zlibWindow, ✓ pngSamples | [Bounded zlib streams and PNG pixel comparisons](../../../tests/library/image/png/check.go) | Check wider PNG color models, interlacing, metadata and streaming behavior. |
| Transport security and credential providers | Go, Erlang/OTP, Unison, BloodLang | ○ ioCoverage | Open | Verify established library integrations with test credentials, certificate validation and capability-scoped access. |
| Reflection, dynamic values and runtime type identity | Go, Lean 4, Unison, Rattle | ✓ dynamicTypes, ✓ digestJobs, ✓ typedWire, ✓ checkedWeb, ✓ checkedCollections | [Public data schemas and checked interprocess values](../../../tests/browser/checked/check.sh) | Extend structured transfers beyond checked JS modules and test compatibility on native hosts. |
| Editors, language servers and documentation | Lean 4, Idris 2, Erlang/OTP, Go, Go+/XGo, Unison | ✓ views | Open | Check navigation, completions and actionable errors against source views and package metadata. |
| Lambda calculus, binding and reduction | Lean 4, Idris 2, Unison, Rattle | ✓ lambdaCore | [Kernel substitution and normalization](../../../tests/host/kernelcheck.sh) | Compare lexical binding, alpha, beta and pure eta laws with compiled closures and test linear capture refusal. |
| Hindley–Milner schemes and unification | Unison, Idris 2, Lean 4 | ✓ scalarInference, ○ principalTypes | [Scalar family inference](../../../tests/targets/scalars.sh) | Principal types in the ML fragment, occurs check, let generalization, value restriction and annotation boundaries. |
| π-calculus, scope extrusion and equivalence | Erlang/OTP, Elixir, Unison | ✓ piCore | [Transfer across OTP and Node](../../../tests/live/bridge/check.sh) | Compare independently replayed reductions for fresh names, choice, cancellation and concurrent handoff. |
| Preflight definitions and runtime capabilities | Wing, BloodLang, Unison | ✓ infraLocal, ✓ phaseEffects, ○ portableResources | [Wavelet messaging topology, local processes and Python client](../../../tests/cloud/check.py) | Capability lifting and least authority on separate hosts, persistent resources and independent workloads. |
| Infrastructure synthesis and lifecycle | Wing, Unison | ✓ infraExport, ✓ foreignWorkloads, ○ infraLifecycle, ○ cloud1 | [OpenTofu messaging exports for AWS, GCP and Azure](../../../tests/cloud/providers.sh) | Live provisioning, updates, rollback and teardown with foreign workloads and provider qualification. |
| Common application library workloads | Go, Go+/XGo, Elixir, Erlang/OTP, BloodLang, Rattle, Wing, Unison, Idris 2, Lean 4 | ○ commonLibrary | [Workload acceptance matrix](../../../docs/roadmap/library.tsv) | Execute each applicable workload on every qualified target, including failure behavior and measured limits. |
