# Wavelet and LawSpec 0.25.0-beta.13

[Install the verified release](#publication) · [Source](https://github.com/goforgedev/wavelet/tree/v0.25.0-beta.13) · [Release files](https://github.com/goforgedev/wavelet/releases/tag/v0.25.0-beta.13)

This record compares work since [beta.12](beta12.md) with the
[combined feature review](reference/features.md). The comparisons identify
related ideas in the eight reference projects. They do not imply identical
implementations or complete coverage. The [pinned inventory](reference/README.md)
also includes unexamined modules. The [DAG](frontier.json) retains open
dependencies for production qualification.

## What changed

| Reference projects | Working behavior and evidence | Boundary |
| --- | --- | --- |
| BloodLang, Rattle, Idris 2, Erlang/OTP, Go | [Two-worker queue](../../tests/resources/portable/real-delivery.sh) checks 60 outcomes per target. Copy elimination keeps this program at 6,963 transient and 3,063 emitted operations within the existing limits. | The JS oracle separately checks intermediate events. |
| Erlang/OTP, Unison, Go+/XGo | [LiveView catalog](../../tests/live/phoenix/browser.cjs) falls back on damaged rows and rejects inconsistent counts before rendering them. | Disjoint, exhaustive dimensions on a trusted snapshot. |
| Lean 4, Idris 2 | [Membership](../../tests/verify/member.lawspec) extends the predicate checks to 4,614 comparisons of results and reads and 25 rejected mutations. | General termination and comparator correctness remain open. |
| Idris 2, Lean 4, Rattle | [Split points and valid indices](../../examples/lawspec/views/py/cuts.py.lawspec) follow a list as it shrinks. Hegel replay reproduces the false law at <code>[[0,0],1]</code>. | JS model, standalone and browser. |
| Lean 4, Idris 2 | [Predicate scans](../../tests/verify/predicate.sh) check the order and stopping point of generated any and all across 3,076 calls. | First-item implications and safe reads in the supported fragment. |
| Go, Go+/XGo, Erlang/OTP | [Exact scalar records](../../tests/library/log/grant/check.go) extend the granted audit to the today and chapter routes. Both 23-response batches matched Go. | Optional fields need explicit rules. Nested schemas remain open. |
| Go, Rattle, Lean 4, Unison | [Catalog and cart](../../tests/browser/checked/values.mjs) exchange typed vectors, sets and maps and preserve element identity through updates. | Opaque handles stay inside one linked artifact instance. |
| Go, Go+/XGo, Erlang/OTP | [Typed problem replies](../../tests/library/oracle/problem_read.go) travel through the granted JSON reader and audit logger. Duplicate fields and decimal or exponent spellings for integer fields are rejected. | Shipped response shapes only. |
| Idris 2, Lean 4, Rattle | [Page offsets](../../examples/lawspec/views/py/window.py.lawspec) draw a focus inside two previously drawn endpoints. A false claim replays at `[81234,81238,81237]`. | Whole two-sided Int32 intervals. |
| BloodLang, Idris 2, Rattle, Erlang/OTP | [Independent pool owners](../../tests/resources/pool/incarnation.rs.wvl) remain distinct across calls. Removing a token comparison changes 42 to 0 on nine targets. | At most three qualifying sites per declaration. |
| Erlang/OTP, Unison, BloodLang, Go+/XGo | [Partial pages](../beta13/live.md#working-with-part-of-a-result) request remote counts before Apply. The browser rejects stale replies. | One LiveView, six synthetic rows. |
| Go, Go+/XGo, Erlang/OTP | [JSON iteration](../beta13/library.md) preserves byte offsets between adjacent values and rejects truncated input. | Bounded JS input. |
| Erlang/OTP, BloodLang, Go, Go+/XGo, Unison | [Finite weighted inputs](../../examples/lawspec/views/py/harness/weighted.py.lawspec) preserve multiplicities. Seven Hegel projects reproduce a failure at 9. | Exact plans of up to 32 slots. |
| Go, Erlang/OTP | [USTAR output](../../tests/library/oracle/tar_writer.go) preserves all four extracted LawSpec package payloads, modes and order. | Header padding can differ from npm. |
| Lean 4, Idris 2, Rattle | [Split reconstruction](../../tests/verify/rejoin.sh) proves the length of take followed by drop and append. | 490 runtime examples separately test contents. |
| BloodLang, Unison, Idris 2, Rattle | [Ability handlers](../../examples/lawspec/views/py/indicator.py.lawspec) run the same procedures with opposite wiring selected per law. | Closed, pure procedures over one ability. |
| Lean 4, Idris 2, Rattle | [Provider proofs](../../tests/verify/imported/cli.sh) check the complete generated collections model and reject stale evidence on either side. | One provider and a checked structural fragment. |
| Go, Erlang/OTP | [Gzip output](../../tests/library/oracle/gzip_writer.go) matches Go headers, payload and trailer for bounded inputs. | Single member with stored DEFLATE blocks. |
| Go, Go+/XGo, Erlang/OTP | [Two-word arithmetic](../../stdlib/math/wide.rs.wvl) feeds PCG. Go and Wavelet resume each other’s worker checkpoints. | Signed and unsigned 128-bit pairs. No arbitrary precision. |
| Lean 4, Idris 2, Rattle | [Byte windows](../../tests/verify/subrange.sh) carry checked offsets. A [separate proof gate](../../tests/verify/octet.sh) checks the indexed read. | Direct window creation costs more with the runtime contract. No extra per-byte assertion ships. |
| Lean 4, Idris 2, Rattle | [Nested quantifiers](../../examples/lawspec/views/py/quantifiers.py.lawspec) keep their own bindings and check the next condition even after an empty domain. | Booleans and payload-free enums only. |
| Go, Lean 4, Unison, Rattle | [Checked JavaScript exports](../browser.md#checked-javascript-exports) carry record and variant identities across modules. All seven views reject a lookalike type. | Opt-in. Handles are local to one linked instance. |
| Go, Go+/XGo, Rattle | The [text pipeline](../../tests/library/text/pipeline/check.sh) processes 131,072 Unicode pieces and matches Go. | JS collection operations with bounded input. |
| BloodLang, Go, Erlang/OTP, Rattle | The [reference FIFO schedule](../../tests/resources/portable/observer-boundary.sh) and timed variant return all six results on nine backends. | The Wasm plan fell from 3,830 to 2,089 operations. The [original live queue](../../tests/resources/portable/real-queue.sh) also runs on nine targets. TaskChecks and QueueDelivery also passed on all nine. The full range of pool programs remains open. |
| Go, Go+/XGo, Rattle, Erlang/OTP | [Integer strategies](../../tests/property/direct/ranges.sh) shrank to 9 and replayed in seven direct Hegel runners. | One quantified Int32 input and one binding. |
| Go, Go+/XGo, Rattle, Erlang/OTP, Unison | [Bound list inputs](../hegel.md#named-list-inputs) shrink and replay at `[0,0]` on five native runtimes. | One list in one comparison law. |
| Go, Rattle, Lean 4, BloodLang, Unison | [Integer sorting](../beta13/library.md#signed-integer-ordering) and duplicate bounds matched Go on five million-element vectors. | Immutable JS vectors. |
| Idris 2, Lean 4, Rattle | [Digit and sign proofs](../../tests/verify/nibble.sh) cover a decoder and its caller across seven syntax views. | Scanner output still needs tests. |
| Go, Go+/XGo, Rattle, Erlang/OTP | [Native Hegel](../hegel.md#a-variable-list-inside-a-record) checks two lists inside repeated records. Python, Rust, Go, Java and .NET shrank and replayed the same false law at `[0,0]`. | Two lists of up to 32 items each and up to 32 fixed Int32 fields. |
| Go, Erlang/OTP, Unison | [Worker sampling](../beta13/library.md#pcg-worker-sampling) partitions the same Go PCG stream across 16 workers. [Timestamps](../beta13/library.md#fixed-offset-timestamps) preserve an explicitly supplied offset and check calendar dates. | Reproducible sampling only. No time-zone database or implicit clock. |
| Idris 2, Lean 4, Rattle | [Dynamic reads](../beta13/proof.md#a-read-bounded-by-a-dynamic-prefix-length) bind the proof to the buffer supplying its length. | The checked index must fit the affine prefix rule. |
| Go, Erlang/OTP, Unison | [HTTP content negotiation](../beta13/library.md#mime-media-types) reads Accept only on the active request and emits Vary on use. | Bounded JSON service. No arbitrary header access. |
| Lean 4, Idris 2, Rattle | [Bufio.dropCR](../../stdlib/io/bufio.rs.wvl) checks the guarded read and resulting length. [Kernel tests](../../tests/verify/kernel.sh) cover universe limits and visible names. | The content of the returned prefix is outside this claim. |
| Unison, Erlang/OTP, Go, Rattle, Lean 4 | [Typed worker calls](../../tests/live/bridge/bridge_test.erl) check each argument against the registered signature and every reply against the channel owner's expectation. | Private OTP port with Int, Bool and Char. No general reflection. |
| Go, Go+/XGo, BloodLang, Erlang/OTP, Unison | [Input strategies](../lawspec.md#select-inputs-with-a-harness) select boundary values or inclusive ranges in all eight views. Hegel shrank a false capacity law to 9 and replayed it. | Single-unit Int32 inputs. A narrow campaign can miss a failure. |
| Idris 2, Lean 4, Go, Go+/XGo, Rattle | [Generic functions](../../examples/scalars/choices.rs.wvl) accept explicit or [inferred arguments](../convert.md#generic-functions-over-portable-scalars) across modules and flat files. The checker validates every instance, including unused definitions. | One or two type parameters over Int, Bool and Char, plus Text on six hosted targets. No type classes. |
| Go, Go+/XGo, Erlang/OTP, Rattle | [Typed CLI arguments](../../tests/targets/arguments.sh) apply a public entry and its preconditions on all nine targets. Seven source views accept the same call and [the minimum signed Int](../../tests/targets/signed.sh). | Scalar input types depend on the target. Arguments are data. They cannot select host operations. |
| BloodLang, Idris 2, Unison, Rattle | [Source checks](../check.md) validate libraries and entry points. Effects reports distinguish declared rights from requirements observed by the checker. | Static traces can include both branches. Totality and workspace-store profiles remain open. |
| BloodLang, Idris 2, Rattle | [Arena checks](../beta13/resource.md) follow owners and checkpoint generation through helpers, branches and projections. Wrong owners and stale aliases are rejected before output in covered cases. | Ambiguous ownership can require a live check. |
| BloodLang, Go, Erlang/OTP | [Recovery tests](../../tests/resources/outbox/README.md) exercise durable request identity, admission, restart, fairness, acknowledgement and safe pruning. | Checked local SQLite stores and a trusted route. |
| Idris 2, Lean 4 | [wvl verify](../check.md#check-a-proof-with-the-independent-kernel) replays proofs on a checked source or another view. [Independent replay](../beta13/proof.md) covers bounded vector reads, disjoint writes, Boolean-indexed return lengths and recursive copy patterns from real sources, generated list contracts, byte reads and signed classifiers. | Specific source forms with checked assumptions. General family elaboration and arbitrary recursion remain open. |
| Lean 4, Rattle, Go | [Property testing](../hegel.md) exercises structured draws, filter health, reduced failures and replay. Java, Go, .NET, Rust and Python call implementation code directly for nested records and lists of signed 32-bit values. | One structured input per law. Python and Rust also check [repeated scalar calls](../../tests/property/direct/choose.lawspec) with independent draw order. The JS model runner also draws nested shapes and exact UInt64 values. |
| Erlang/OTP, Unison, BloodLang | [Named BEAM modules](../targets.md#calling-wavelet-from-erlang-or-elixir) expose checked pure functions to an existing VM. The [live build](../targets.md#build-a-calculation-for-the-browser-and-beam) produces paired Wasm and Erlang artifacts with a checked deployment manifest. The [LiveView test](../beta13/live.md) executes the same public computation locally and remotely. | First-order scalar functions, deployed ahead of time. The service owns private inputs. |
| Unison, Erlang/OTP, Go | [Browser Wasm imports](../browser.md#use-a-wavelet-scalar-calculation-in-a-page) connect typed Wavelet page code to the same public filter as the service. [Offline tests](../../tests/browser/wasm/check.sh) check clicks, pixels, WebGL cleanup and repeatable inline maps. | Trusted scalar modules. The browser still hosts the page and graphics runtime in JavaScript. |
| Unison, Erlang/OTP, Idris 2 | [Worker transfers](../../tests/live/worker/check.sh) move a reply address twice while a one-use type prevents local reuse. [OTP checks](../../tests/live/actor/check.sh) cover owner monitors, cancellation and restart. | The [Wasm pool](../workers.md#run-a-pure-calculation-in-a-separate-process) uses fresh restricted processes for scalar calls. The [OTP to Node bridge](../beta13/live.md#passing-a-reply-between-runtimes) checks revocation on a private local pipe. Remote hosts remain open. |
| Go, Go+/XGo, Erlang/OTP | [Typed HTTP errors](../beta13/library.md#http-problem-replies) and [SQLite pages](../beta13/library.md#bounded-sqlite-pages) preserve NULL, empty text and zero. A missing release breaks the 320-query test. | Requires explicit null markers. Status and payload limits depend on the handler. |
| Go, Lean 4, Idris 2 | [Calendar](../beta13/library.md#gregorian-dates) passed six laws on nine targets. The long Go comparison exercises the 400-year Gregorian cycle. | Integer dates. No time-zone database. |
| BloodLang, Idris 2, Erlang/OTP | [One-use worker transfers](../../tests/resources/portable/worker.sh) check ownership before lowering a statically selected task. The full module and its manual consumer returned 102 on all nine targets. | Two of 61 Wasm entry checks needed explicit witnesses. |
| Lean 4, Idris 2, Rattle | [Byte lookup proof](../beta13/proof.md#affine-indices-into-immutable-byte-tables) checks the affine index and literal table used by BinaryHex.digit. | Printable ASCII tables up to 64 bytes. |
| Go, Go+/XGo | [Library comparisons](../beta13/library.md) cover text, parsing, Unicode, paths, bit operations, bounded slices, stable text sorting, UTF-8 CSV field positions, binary varints and ranges. [Exact binary64 tests](../../tests/library/text/float.lawspec) cover parsing and shortest decimal output. | Operations have different target profiles. Compare at the operation level before relying on a package. |
| Go, Rattle, Lean 4, Idris 2 | [Immutable map histories](../../tests/resources/portable/stamps.rs.wvl) distinguish overwritten values from older snapshots and test missing reads. | Local integer and Claim maps on the portable profiles. Arbitrary collection signatures remain open. |

LawSpec itself is implemented in the Wavelet tree. In addition to the
language comparisons, the conversion suite checks eight input views
against eight outputs. Browse [the Python-style examples](../../examples/lawspec/views/py/),
including [a split signature](../../examples/lawspec/views/py/headers.py.lawspec)
and [a checked proof](../../examples/lawspec/views/py/volume.py.lawspec).
The [CLI matrix](../../tests/lawspec/dialects/check.py) checks canonical
bytes, repeated formatting, imports, execution, false laws and proofs.

The [phrase example](../../examples/lawspec/views/py/phrases.py.lawspec)
passes on the standalone engine, Hegel and in Chrome. All eight views
reject the substituted call. An additional compatibility probe used the
standalone reference checkout at `7f8df819`. For each tracked
`.lawspec` file, run `wvl spec convert "$file" --to py --check`
in an isolated archive. Before and after adding phrase names, short
law names, exports, wrappers and async declarations, the pass counts
were 161 and 211 out of 424 paths. Of 253 distinct byte sequences,
103 and 127 passed. No passing file regressed. The archive contains
negative cases and repeated fixtures. With finite witnesses, the
[reproducible probe](../../tools/parity/lawspec.py) accepted 221 paths
and 132 distinct inputs. With numeric titles and review metadata the
same probe accepts 239 paths and 140 distinct inputs, retaining all
previous successes. Adding harnesses increased that to 256 paths and 149
distinct inputs without losing any previous success. Binding integer draws into list
strategies brought the counts to 272 paths and 153 distinct inputs,
again without losing a previous success. The next grammar pass accepted
286 paths and 164 distinct inputs, retaining all previous successes.
These results measure conversion. Some retained constructs, including
stateful handlers, have no execution path. The unmodified
`acceptance/rc1-composition/effects.lawspec` passed standalone.
The [indicator](../../examples/lawspec/views/py/indicator.py.lawspec)
passed Hegel and Chrome with two alternative handlers. Both laws from the original rc1 law-metadata
example ran in the standalone engine. The [review fixture](../../examples/lawspec/views/py/review.py.lawspec)
also runs in Chrome. Its deliberately false companion fails in all eight views.

For an execution check, use the solution directories in the reference
archive under `learn/exercises/{sorting,weak-properties,shrinking}`. All
three original pairs of Tests and Harness files ran with Wavelet sorting
and deduplication bindings. Each exercise passed three laws in Hegel and
the standalone runner. The [sorting example](../../examples/lawspec/views/py/sorting)
uses a separate regression. Hegel shrinks a sorter losing duplicates to
`[0,0]` and the replay must report the same law.

```sh
python3 tools/parity/lawspec.py /path/to/standalone-lawspec /path/to/wvl > results.tsv
```

This measures structural conversion only. Execution requires separate
checks. [Local law templates](../../examples/lawspec/views/py/short.py.lawspec)
and same-named functions resolve independently.
[Documented examples](../../examples/lawspec/views/py/parcels.py.lawspec)
exposed a false pass. A wrong parcel label originally passed with two
reported laws. Three fenced examples now add three separate cases.
The [Hegel regression](../../tests/property/descriptions.sh) changes the
label and replays the named failure. The template and fence checks
leave recorded project values and linked references open.

## Integration checks

* The [Go bridge](../go.md) calls 90 functions in nine standard
  packages. The [additional cases](../../tests/targets/go/check.sh)
  cover HTML, URL and regexp escaping, quoting, Boolean formatting and
  UTF-8, including conversion between Char and Go runes.
  The [typed JSON writer](../../stdlib/encoding/json_marshal.rs.wvl)
  checks nested reply data against the bytes produced by Go.
* Go and Go+/XGo informed typed URL queries and the
  [duration parser](../../stdlib/time/duration_text.rs.wvl) for worker
  timeouts, along with the
  [route table](../../stdlib/net/routes.rs.wvl). The wire checks exercise
  escaped separators, bodyless HEAD and 405 Allow. The browser and service
  accept the same local references in the covered subset.
* BloodLang, Idris 2 and Erlang/OTP informed linear handling of checkout
  and reply rights. The [manual lease consumer](../../tests/resources/portable/manual-api.sh)
  runs across nine targets with a subset of the pool declarations. The
  [admission checks](../../tests/resources/portable/admission.sh) exercise
  pending requests and refusal of a reused continuation. The
  [SQLite fixture](../../tests/resources/restart/README.md) forces a reader
  to block receipt cleanup before killing the writer after commit.
* The [LiveView deployment check](../beta13/live.md) changes both artifacts,
  revokes the former tab's preview and restores the last committed address
  after reload. [The local Erlang port](../beta13/live.md#passing-a-reply-between-runtimes)
  selects a checked scalar computation by digest. Two jobs with different
  types return in reverse order through one-use reply addresses. The
  owner can also poll one unfinished job, collect a second result and
  revoke the first. The comparison with Unison covers named, compiled pure calculations.
* The [kernel command](../check.md) checks shipped JSON, UTF-8 and ZIP
  classifiers, including the negative JSON hex sentinel. [Decoded length](../../tests/verify/quotient.sh) carries a checked quotient bound in the shipped BinaryHex module. Checks also cover
  [byte order](../../tests/verify/words.sh) and [UTF-8 assembly](../../tests/verify/utf8.sh). The Idris 2 and
  Lean 4 comparison concerns specific proof rules, with arbitrary dependent
  families still open. [Signed affine claims](../../tests/verify/affine.sh)
  cover hexadecimal sizing, restoring the sign of a decoded word and
  the ordering key for a [shapefile coordinate](../../stdlib/encoding/shapefile.rs.wvl).
  The kernel checks interval coverage, guard decisions and signed carry
  evidence. The source translation and endpoint argument still need trust.
* Go and Erlang/OTP informed the [compression tests](../../tests/library/compress/zlib/check.go).
  Wavelet checks the stream's advertised history window before copying.
  The optional [Go PNG corpus](../../tests/library/image/png/check.go)
  compared 800,784 sample bytes from 11 images. Four malformed inputs
  and five outside the supported profile were refused.
* BloodLang, Idris 2 and Erlang/OTP informed the
  [completion tests](../../tests/resources/portable/completion.sh).
  A ticket or one-use task must reach the selected queue transition.
  The tests include retirement, expiration and duplicate-use controls.
  These are focused programs under a finite code budget.
* Go, Erlang/OTP and BloodLang informed the [log delivery checks](../../tests/library/log/grant/check.sh).
  One cooperative caller writes bounded records through a named writer,
  checks cancellation and reports how many bytes were written. Durability
  and concurrent delivery remain open.

[Granted JSON input](../../tests/library/encoding/json_decoder/check.sh)
retained all 46 HTTP replies across short reads. The 63 grant cases
and 58 audit cases are separate from the in-memory module counts.
The [library suite](../beta13/library.md#tests) covers 59 modules,
390 laws and 668,021 direct comparisons with Go. The grant oracle uses
exact integers, including 9,007,199,254,740,993. An invalid log budget
fails even when no record reaches the writer. The [paired-read
checks](../../tests/verify/paired.sh) cover a necessary length condition
for a successful list comparison. The runtime tests also check contents.

## Converted application evidence

At Atlas commit `46f9f31c5`, all seven views of the 147-file
`wavelet` directory built the [classic page directly](../../tests/convert/atlas.sh).
An earlier development build produced this SHA-256 in every view.
`62112bc009200cbd0fe670410ff7a4784213979c20d9a83cf2c51e8b38b0094d`

It used esbuild 0.28.2 and the original camera dependency. All six alternate
trees converted back to identical Rust-style Wavelet sources. Using the
prepared data snapshot, the Python-style build passed the Atlas reader,
history and scroll checks in Chrome. These checks cover selected
workflows. The full application parity inventory remains open.

## How to verify a checkout

Start with [bootstrap instructions](../format.md) and the
[acceptance script](../../tests/conformance/accept.sh). Use a clean copy
of the same source revision throughout qualification. Point WVL_STDLIB
at its standard library. Run `python3 tools/frontier.py` to check graph
integrity and print the next eligible tasks.

The integration archive at `0f5e962` passed the 20 test groups used in
the first rehearsal. The second archive at `ab49db5` passed all 20 groups,
including direct Python and Rust Hegel on lists and flat products.
Archive `0140a16` passed all 20 groups including Wasm scalar exports, 49 Wavelet and 64 LawSpec conversion pairs. Archive `1f35cd6` passed all
20 groups including exact Hegel UInt64 draws and process isolation.
Archive `53d41b6` passed all 20 groups including the project view
resolver, host audit and typed browser imports. Archive `7a83a11` passed all 20 groups
including LawSpec review metadata and the granted directory matcher.
Archive `62ffe91` passed 20 groups with independent proof replay and
guarded nested Hegel inputs. A separate release rehearsal from `9e9dc55`
built both archives, installed them offline with an empty npm cache and
passed 64 conversion pairs using the installed tools. The rehearsal used
a disposable local commit. Its archives are excluded from publication.

Two other load runs caught SQLite contention during receipt cleanup and
outbox recovery. Both tests now distinguish nonblocking admission from
the waiting time allowed for a commit. The forced reader barrier and
four concurrent restart runs passed. Three concurrent runs of the
outbox fixture passed, including rollback under a sustained reader.
The archive at `49ef459` passed all 20 groups after these corrections
and the inventory update for 90 Go bindings and two HTTP effects. It also
covers signed minimum literals, typed CLI arguments and nonblocking
reply collection.
Archive `53a8cde` passed all 20 groups. A second package rehearsal from
`59452f5` rebuilt both packages and installed from an empty offline cache.
The installed tools identified themselves as beta.13, ran three LawSpec
projects and passed the 64 conversion pairs. This rehearsal also used
a disposable commit. The ZIP independently ran the catalog, Hegel and
paired Wasm and BEAM build. Archive `59452f5` passed all 25 groups when
the qualification run was split across more workers. Archive `232b67c`
passed all 30 groups, including the separate native Hegel and proof runs.
A later run at `f2fe976` caught an adapter regression. The generated
list equality helper had assumed a local layout for an imported segment.
The generator now selects the helper after resolving the unit's bindings.
The [segment test](../../tests/lawspec/examples/check.sh) requires the
good list and rejects a shortened segment. Automatic comparison proofs
cover local layouts only. The [guard regression](../../tests/property/guards.sh)
also requires identical Hegel plans for `::` and `of type`. Specifying the
first offset in a harness leaves both later bounds in force.

Linux
x86-64 runs here use Podman emulation. A hardware run remains outstanding.

## Publication

[Release source](https://github.com/goforgedev/wavelet/commit/b4c7451e20ef73313efaef16fa85346769be7133)
passed [GitHub Actions](https://github.com/goforgedev/wavelet/actions/runs/53133121608) and the 30 groups of the acceptance run. These include 39 project
checks, 56 target matrix outcomes, 126 adverse cases, nine separate
artifact runs, 49 Wavelet and 64 LawSpec conversion pairs. The compiler
was bootstrapped from the pinned beta.12 package. Two successive
self-builds matched. The SHA-256 of the executable is

`651e4e74651f7c09ba93b276713ccb58968dc49c637c463f611709c66b4a5de9`

The [release assets](https://github.com/goforgedev/wavelet/releases/tag/v0.25.0-beta.13)
matched all five local files after download. The two npm archives installed together
from an empty offline cache. The installed CLI ran the 64 conversion
pairs, compiler projects, two volume proofs, the Atlas law example and
the Hegel list tests, including counterexample replay. There were 1,833
identical files shared by the Wavelet npm and ZIP archives.

### Install from npm

The public registry served
[Wavelet](https://www.npmjs.com/package/@goforgedev/wavelet/v/0.25.0-beta.13)
and [LawSpec](https://www.npmjs.com/package/@goforgedev/lawspec/v/0.25.0-beta.13)
as `latest` during verification. Both packages pointed to
`goforgedev/wavelet`. LawSpec depends on this exact Wavelet version.
Both public tarballs matched the GitHub release byte for byte.

The [public installation test](../../tools/npm/verify-public.sh)
installed both packages with an empty cache and no account credentials.
It checked command resolution and versions, ran `wvl doctor --check`,
converted the canonical examples to Python and back, compared both
trees and ran the Atlas example and compiler rules.

```sh
npm install --save-dev --save-exact @goforgedev/wavelet@0.25.0-beta.13 \
  @goforgedev/lawspec@0.25.0-beta.13
npx wvl --version
npx lawspec --version
npx wvl doctor --check
npx lawspec project rules
```

### Install from the GitHub release

Use Node 26 and npm in an empty directory. The following commands use
the GitHub CLI to obtain the two matched archives.

```sh
v=0.25.0-beta.13
gh release download "v$v" --repo goforgedev/wavelet
shasum -a 256 -c SHA256SUMS
npm install --prefix "$PWD" --ignore-scripts --offline \
  "./wavelet-$v.tgz" "./goforgedev-lawspec-$v.tgz"
export PATH="$PWD/node_modules/.bin:$PATH"
wvl --version
lawspec --version
wvl doctor --check
lawspec project rules
```

### Library results from the tagged tree

| Suite | Modules | Hegel laws | Comparisons with Go |
| --- | ---: | ---: | ---: |
| Archives | 8 | 63 | 28,720 |
| Binary | 5 | 30 | 84,423 |
| Scalar | 13 | 83 | 160,523 |
| Service | 11 | 87 | 37,265 |
| Streams | 8 | 45 | 66,736 |
| Text | 14 | 82 | 290,354 |
| All | 59 | 390 | 668,021 |

Each module passed its standalone suite. The comparisons exercise
specific inputs against Go. They exclude the additional live HTTP and
grant trials. See [the library record](../beta13/library.md) for limits.

### External checks

The [reference probe](../../tools/parity/lawspec.py) against `7f8df819`
accepted 286 of 424 paths and 164 of 253 distinct inputs. All individual
results matched the final development baseline. This is syntax conversion
evidence. A successful conversion alone says nothing about a law's truth.

The final executable built all seven views of the 147 Atlas sources at
`46f9f31c5914beb7cf05e77aa08f5f9e03f8c763`. The six reverse conversions
matched the direct Rust-style sources, and all seven classic pages were
byte-identical at 1,904,276 bytes. The SHA-256 was

`28d433847038a0aede9ae9dc319ed268a3e7fe939aa1ef55ac604e75652f6419`

Run the [page check](../../tests/convert/atlas.sh) from the directory
containing the archived `wavelet/` folder. Pass `"$PWD/wavelet"` to the
script and use esbuild 0.28.2. The relative path in the generated comment
affects the digest. The earlier page also had different collection
helpers and older ByteView and JsonStream code. These checks verify the
build. They leave product-level parity with the original app open.

At Atlas revision `4a292bae7638723d79b270a089f6af7c8931d823`, all
141 specifications in `lawspec/frontend/laws` converted to Python, Rust,
ML, Elixir, Lisp, Logo and the LawSpec-flavored view. Each of the seven
restored directories matched the directly converted canonical directory.
All 141 original file hashes were unchanged.

For each entry, copy the named unit and its transitive imports into a
separate directory. Run `lawspec check` and `lawspec generate --target
wavelet` with that directory as `--units`. The 141 units have 620 direct
imports. All 140 law-bearing entries checked and generated, with a
contiguous function sequence matching each reported law count. Their
14,271 case occurrences include repeated dependencies. The remaining
unit, `atlas.exploration_model`, declares six handles. Checking it alone
reported a missing law and generation reported no exportable model,
type or law.

For `atlas.map_app_region_events`, the installed CLI emitted 812 distinct
binding names. All occurred in the generated scaffold, comprising 655
adapters, 92 handles and 65 equality functions. This check measures
generation. It does not supply those application implementations or
execute the 317 cases.
