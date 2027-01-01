# Development after beta.13

The [published compiler and LawSpec](beta13.md) are pinned to the release
tag. The compiler changes below require a rebuild of the current tree.
Atlas uses the two exact public beta.13 packages.

## Results and remaining work

Seven checks passed from the twelve ready at `b3822d8`. These cover
composite pool histories, public type transfers, closed generic choices,
regenerated syntax views, native structured property tests, standalone
unit conversion and the supplied Atlas mention graph.

The original five remaining checks concern source proofs, the compiler
host, physical Linux, Atlas types and Atlas law tooling. Two more checks
became ready for full I/O coverage and runtime parity with standalone
LawSpec. Use `python3 -B tools/frontier.py` for the current count.

| Area | Observed behavior | Remaining acceptance work |
| --- | --- | --- |
| Pool ownership | [Nine callbacks](../../tests/resources/portable/chains.sh) preserved the old receipt and the next generation on all nine targets. Reversing the reads changed 102 to 201. A false intermediate guard trapped. The oversized input failed scalar compilation. | [Composite histories and public receipt traces](../beta13/resource.md#pool-history-across-helpers-after-beta13) now pass on all nine. General record map keys and unbounded frames remain open. |
| LawSpec | [Conversion](../../tests/lawspec/dialects/check.py) restored set literals, typed mailboxes and selected model declarations. Eleven recovered inputs passed every eight-by-eight conversion, giving 704 comparisons. | Resource declarations, embedded harness directives and workflow stages now round-trip. Unsupported runtime constructs such as mailbox declarations fail explicitly during generation. |
| Wavelet views | [All 49 pairs](../../tests/convert/check.sh) executed and preserved the vector and SQLite checks. Missing grants, false proofs and double use failed. | [Regeneration](../../tests/views/regenerate.sh) now checks all 21 sources and byte-identical bootstraps. |
| Native testing | [Layout](../../tests/property/direct/layout.sh) and [direct execution](../../tests/property/direct/check.sh) covered five native layouts, adverse widths and shrinking with replay. | [Multiple laws](../../tests/property/direct/suite.sh) and [opaque bindings](../../tests/property/direct/handles.sh) now shrink and replay on all five profiles. Nested opaque fields and multiple observers remain open. |
| Types, proofs and host | [Scalar inference](../../tests/targets/scalars.sh), [nominal JS identity](../../tests/browser/checked/check.sh), [live exports](../../tests/targets/live/check.sh), [affine proof replay](../../tests/verify/affine.sh), [seed integrity](../../tests/host/bootstrap.sh) and [authority inventory](../../tests/resources/inventory/check.sh) passed. | [Closed type constraints](../../tests/targets/constrained.sh) and [data transfers](../../tests/browser/checked/transfer.mjs) now pass. General dependent families and complete I/O coverage remain open. |
| Hardware | The ninth target used Podman emulation. The [physical host check](../../tools/targets/qualify-linux.sh) refused the Arm64 development machine. | Run the native checks on x86-64 Linux with physical machine provenance. Virtualization detection alone cannot establish that provenance. |

The standalone corpus at `7f8df8192dd8368255819eddd1c7530644c8160b`
now converts all 423 unit paths, up from 301. The one other file is
a template directive. Each of the 252 distinct units returned identical
canonical bytes through all eight views, for 2,016 comparisons. The CLI
also passed all 64 source and destination pairs on the execution suite.
[Split headers](../../tests/lawspec/dialects/projection.rs.wvl) cover
comments before and after a law title.

For a repeat run, point REFERENCE to the standalone checkout, RELEASE
to the earlier compiler and WVL to the rebuilt compiler.

```sh
python3 -B tools/parity/lawspec.py "$REFERENCE" "$RELEASE" > before.tsv
python3 -B tools/parity/lawspec.py "$REFERENCE" "$WVL" \
  --baseline before.tsv --require-units --roundtrip > after.tsv
```

The round-trip option writes each distinct accepted input in all eight
views and compares the restored canonical files byte for byte. It checks
the input hashes again afterward. Conversion alone does not establish
that the runtime can execute a declaration.

One file under `templates/` contains only the preprocessor directive
`//@ eq-set-operations-source`. The reference generator registers it
in `dev/Generate.hs`. Its expanded unit lives under `test/fixtures/`.
The `--require-units` option requires the CLI to reject that exact
directive without writing and convert every unit, including the expansion.

[Source proof replay](../../tests/verify/rows.sh) now checks the original
truth table independently for up to four Boolean inputs. Replacing a
guarded implication with a constant produces a theorem the kernel can
prove. The source audit must reject that substitution.

The [I/O audit](../resources.md) exercises 282 library foreign signatures,
including 176 browser calls and 90 comparisons against Go. Refused browser
operations count as exercised paths. The ledger distinguishes runtime
cleanup from the ownership checks the compiler actually enforces.
[SQL result owners](../node.md#scoped-sql-results) must be consumed once.
The live SQLite tests cover both exits, a callback failure and recovery.
Two missing-release mutations failed the runtime tests. Nine invalid
programs failed compilation. Raw SQL handles still need manual release.

## Private Atlas port

The original work graph had two starting streams and twenty downstream
streams. Mapperino depended on the map, making 21 downstream checks.
The private branch at `d17bf8785` also includes separate checks for
geographic closure and mention lookup. The 25 entry checks passed in
batches. To reproduce them, run these commands from the Atlas checkout.

```sh
npm --prefix wavelet ci --ignore-scripts
node wavelet/parity/audit/start.mjs --all
python3 -B wavelet/parity/audit/ledger.py --plan
python3 -B wavelet/parity/audit/ledger.py --require-complete
```

The final command still fails. Of 1,766 pinned Rust and F# paths,
30 have complete evidence, 80 are partial and 1,656 are pending.
Keep the full acceptance dependencies in the graph. Browser checks use
a private snapshot. The service test uses five disposable sections.
The shared locks, authoritative graph, deployment and reference fixtures
remain unchanged. Neither owner participation nor an external review
is needed to run the independent checks.

The closure comparison included 3,756 graphs. Of 17 pinned laws, eleven
ran and six only passed checking. The name index covered 4,337 identities, 1,335
source records and all 105 merge pairs. The schema 53 comparison used
31,102 KJV texts and 35,841 incoming links. The 41,377 ordered rows
matched the reference before review. Five rendered probes passed on both
HTTP routes. A separate text rebuild changed the case of Aristarchus
in Acts 20:4 and produced a location discrepancy. Donovan owns the
source-text decision. It is outside the Wavelet port's acceptance work.
The comparison uses the supplied text index. It does not certify a
fresh graph rebuild.

The private types suite ran 85 selected laws and 34 Rust tests. It
compared all 65,536 waypoint ordinals, 3,502 wire inputs and 143 ordered
objects. The separate canonical JSON suite matched Rust on 453 accepted
inputs and 2,886 exact refusals. It caught a duplicate-key mutation.
Nine original Rust tests and all 59 original laws ran with 60 Wavelet
bindings. Both byte readers matched all 3,339 Rust cases. Constructors
and typed field readers matched another 6,192 observations. Changing
object construction to keep the first duplicate and allowing 256 in
an unsigned byte both failed the laws.

Reference parsing was compared on 9,895 inputs, including long invalid
strings that previously overflowed the stack. All eight CLI error laws
ran. The original Rust implementation matched 32 observations. The saved-exploration example
matched both lines of an archived compatibility run.

The compile planner passed eleven quantified laws. It matched 266 Rust
command probes and 20,178 planning decisions. The test compares worker
commands as data and never launches them. Substituting the first worker
phase for the second failed the command law.

The exact reader groups adjacent verses and Book of Concord paragraphs.
It matched 515 Rust requests including 198 refusals, six original laws
and four Rust property tests. Balanced traversal handled 8,192 sparse
ranges and stopped at the first failed callback. The caller supplies
integer tokens for values and errors. Database integration is separate.

## Three rounds of executable checks

These are bounded prerequisites of the open proof, runtime and I/O
goals. Use a fresh compiler built with the pinned beta.12 bootstrap
recipe below. The tests require Node and Chrome. Each row depends on
the one above it within the same column.

| Round | Source proofs | LawSpec | Browser resources |
| --- | --- | --- | --- |
| 1 | [Check acyclic helper calls](../../tests/verify/finite_calls.sh) | [Check closed binary operators](../../tests/lawspec/algebra/closed.py) | [Dispose failed or abandoned pages](../../tests/resources/page/check.sh) |
| 2 | [Replay and independently audit nested calls](../../tests/verify/calls.sh) | [Run directional laws over exact integers in eight views](../../tests/lawspec/workflows/views.py) | [Claim devices exclusively and handle driver failures](../../tests/resources/gpu/boundary.sh) |
| 3 | [Verify a temporary theorem over the shipped Boolean module](../../tests/verify/seed_calls.sh) | [Compare Boolean equations exhaustively](../../tests/lawspec/algebra/exhaustive.mjs) | [Consume one-use owners and draw through borrowed frames](../../tests/resources/gpu/check.sh) |

```sh
out=$(mktemp -d)
bash tools/convert/from-beta12.sh "$BETA12" "$out/wvl"
check_round() {
  python3 -B tools/frontier.py --wvl "$out/wvl" --start "$@"
}
check_round finiteHelperChain closedAlgebra pageLifetime
check_round kernelHelperChain exactAlgebra glClaim
check_round seedBoolReplay booleanAlgebraAudit frameOwner
```

The [Python view](../../examples/lawspec/algebra/algebra.py.lawspec)
preserves 19 quantified laws and 23 examples. All eight views detect an
incorrect right division adapter for subtraction. Across 27 finite
instances, every one of 25,952 generated verdicts matched the independent
Boolean equations. Higher-order partial applications remain outside
this algebra fragment.

[Proof calls](../finite-proofs.md#local-boolean-helpers) allow four
helper edges and 128 expanded calls. The CLI validates each segment in
a qualified name. A changed leaf requires new evidence even if its truth
table is the same. Three real consumers ran with the seed test.

[Scoped WebGL](../resources.md#page-lifetime-and-graphics-ownership)
covers devices within one generated runtime. Two missing releases and
nine invalid programs were detected. A failing fragment shader released
both shaders. Raw handles and separate JavaScript runtimes can still
bypass the scoped API.

## Further checks on the open frontier

* [Sequential workflows](../lawspec.md#executable-sequential-workflows)
  run typed order validation and pricing steps and preserve the first
  failure. The [wrapped order example](../../examples/lawspec/ordering/)
  runs the original four quantified laws and seven examples. The same
  forged quantity fails in all eight views.
* [Local Boolean helpers](../finite-proofs.md#local-boolean-helpers)
  are independently rechecked against the source. The proof binds the
  actual helper bodies and argument order.
* [Owned browser buffers](../../stdlib/browser/owned_packed.rs.wvl)
  distinguish writable and sealed owners. The live browser checks cover
  stale handles, cancellation, failed edits, nested reads and release.
  Four omitted releases and twelve invalid programs failed as expected.
* [Closed kernel declarations](../kernelcheck.md) can be checked from JSON
  and replayed against saved receipts. Both inference and normalization
  matched the independent Python kernel on seven archived inputs.

## Compiler and host checks

Run `wvl selfhost --self-check` to rebuild the compiler three times in
a temporary source tree. Use `wvl selfhost --archive DIR --stages 2`
to keep the source manifest, seed, stages and report in a new directory.
The compiler reads the checkout's bootstrap source set when run from
its root. Otherwise it uses the installed package's source tree. Each
stage runs in a separate Node process with an empty PATH, a temporary
home and a local standard library. It must answer a fresh arithmetic
challenge derived from the seed. With two or three stages every rebuilt
compiler must have identical bytes. With one stage the report records
`repeated: false`. The seed can differ from the first rebuild.

[The host test](../../tests/host/selfhost.sh) recomputes the file digests
independently, compares two stages, checks the arithmetic and protects
existing output. Use `wvl typecheck --entry Shop.main examples/constrained`
for the historical file-checking command. It uses the same compiler as
`wvl check`. Legacy stage-zero comparison and JSON checker emission flags
remain unsupported. The host still has filesystem and child-process
authority. The empty search path is a reproducibility check. It does
not isolate arbitrary untrusted code.
