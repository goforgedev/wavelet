# Wavelet release graph

See the [field report and proof, mobile and migration milestones](field-report.md)
and the [three-level follow-up](field-frontier.md).

[Wavelet Explore](explore.md) tracks the separate teaching application and
its reusable library requirements. The [three-level report](explore-frontier.md)
tracks every node reachable from a1fd752 through level three.

Run `python3 tools/frontier.py` to validate the [dependency graph](frontier.json)
and print all eligible work. The graph retains the earlier Wavelet and
Atlas nodes. A checked item records its stated scope. Each new stage
links to executable evidence or the published artifact inventory. Public
installation requires a separate registry check after a release is built.
See the [beta.15 verification record](beta15.md), the [three-level assessment](beta15-frontier.md),
the [beta.14 verification record](beta14.md), [beta.13 release verification](beta13.md), [beta.12 verification record](beta12.md) and
[release instructions](../release.md).

See [current resource, type and proof checks](../guarantees.md) for the executable evidence and open dependencies.

A separate development archive tagged `last-bootstrapped-commit` holds the 0.23 implementation, original graph, test harnesses and evidence. Its 92 recorded completions out of 100 are historical. The Wavelet-only tree must requalify those results. T2 accepts Podman with x86-64 emulation for development. R1 still requires physical Linux x86-64.

## Production requirements for 1.0

The active release root is `prodEvidence`. It blocks both language and
standard library 1.0. Use the following commands in the checkout.

```sh
python3 -B tools/frontier.py --release
python3 -B tools/frontier.py --starts
python3 -B tools/frontier.py --start infraLocal --wvl "$WVL"
python3 -B tools/frontier.py --start infraExport --wvl "$WVL"
```

The release report returns nonzero until every required dependency has
evidence. The CLI also refuses to build or check stable versions from
1.0 onward while qualification is open. It reads the graph without
running project code. [Tests](../../tests/host/qualification.py) compare
the CLI's blockers against the graph and inject missing and circular
dependencies. Prereleases stay available. The cloud export test installs
pinned OpenTofu providers and validates schemas without an account.

| Gate | Required acceptance |
| --- | --- |
| [Infrastructure](../infrastructure.md) | Provision locally and on AWS, GCP and Azure without an application. Attach a separate workload, verify rights and run the whole lifecycle from direct deployment and exported plans. Qualify ECS, EC2, AKS, GKE, Cloud Run and Compute Engine. |
| Language foundations | Compare lambda terms with compiled closures, infer principal schemes in the Hindley–Milner fragment, and replay π-calculus reductions against communicating processes. Specify where effects, dependent indices and linear use require explicit types or restrict reductions. |
| Processes and distribution | Exercise Erlang/OTP and Elixir protocols, supervision, upgrades and LiveView recovery. Verify Unison-style dependency identity, placement and migration across hosts. |
| Proof and ownership | Check Lean 4-style proof terms independently, Idris 2-style quantities and erasure, Blood-inspired effects and Rattle-inspired refinement through machine behavior. Include negative controls and state the trusted boundary. |
| [Everyday library](library.tsv) | Cover each workload with common operations, failure paths, interoperability, bounds, examples and diagnostics. The linked entry evidence is a starting point. A test of one operation leaves the wider workload open. |
| [Reference accounting](reference/features.md) | Track the ten source trees including Go and Go+/XGo. Require a disposition for every inventory entry, with a test or a documented difference. Counts alone earn no parity credit. |
| Operations | Reproduce builds, upgrades, provenance and rollback. Enforce measured resource and latency budgets, incident drills, support windows and clean installation on qualified hardware. |

For each library row, record which targets support the operation directly,
which require an explicitly granted adapter, and which must reject it.
Test successful use, refused input, exhaustion and recovery wherever
applicable. Check normal and adversarial fixtures against independent
implementations and retain the compiler and environment identities.
Applications and service owners should add missing recurring workflows
to the matrix as they exercise the language.

## Starting work before all dependencies finish

`python3 -B tools/frontier.py --starts` lists every open node, its entry
checks and the dependencies still needed to finish it. For example, the
Atlas reader can exercise the private snapshot while full navigation
parity remains open. A successful entry check never changes the graph.

Run a selection from this checkout. Set `WVL` to a compiler rebuilt from
this tree. Set `ATLAS` to the private checkout of `lane/codex/WAVELET`
with locked dependencies installed under `wavelet/`.

```sh
python3 -B tools/frontier.py --start fullpool --wvl "$WVL"
python3 -B tools/frontier.py --start reader mapLayers --atlas "$ATLAS"
python3 -B tools/frontier.py --start host law-tools \
  --wvl "$WVL" --atlas "$ATLAS"
python3 -B tests/frontier.py
```

The runner checks every requested name and required checkout before
launching a test. Each shared check runs once per invocation. Failures
produce a nonzero exit after independent checks have had a chance to run.
The [post-release verification record](after-beta13.md) gives the
tested scope and the remaining acceptance work.

## Cross-language review

The [combined feature review](reference/features.md) names the languages
behind each comparison, its prerequisites in the graph, executable
evidence and the remaining acceptance test. See the [reference inventory](reference/README.md)
for the pinned source names and what those names can establish.
The [latest LiveView example](../beta13/live.md) describes where to place
a calculation and which behavior the browser integration actually exercises.

## 0.25 development checks

The [root manifest](../../wavelet.rs.wvl) records thirteen focused runner, formatter, binary reader, JSON, finite-domain and browser checks. [Project commands](../projects.md) describe how to repeat them. The compiler rebuilds reproducibly on the current Arm64 host. The external seed still supplies file, process, HTTP and browser transport. The retained application profile targets browser JavaScript.

These checks extend the development evidence. The historical release count does not certify the new tree.

## Work after the source transition

| Gate | Needs | Evidence required | Status |
| --- | --- | --- | --- |
| W1 | H24 | Rebuild the Node compiler twice offline from Wavelet and compare all bytes on Arm64 and emulated Linux x86-64 | Development check |
| W2 | W1 | Recreate or audit the external host frame and bring the remaining 0.23 commands into the Wavelet CLI | Open |
| G1 | W1 | Run direct, indirect and nullable left recursion, actions, failures and a user grammar | Development check |
| G2 | G1 | Define and regenerate all seven syntax views and printers from the language library, preserving identity | [Rebuilt and checked all 49 paths](../../tests/views/regenerate.sh) |
| L1 | G1 | Read, check, test and prove a Wavelet-authored specification through the standard library | Seven syntax views and unary model proofs |
| L2 | L1 | Run the same generated property program with every target and retain negative cases | Positive and negative checks across nine targets |
| L3 | L2, G2 | Migrate standalone LawSpec syntax, prelude, effects, integrations, adapters, reporting and regressions before retiring its compiler | Open |
| B7 | W1 | Build a retained DOM counter and run independent Canvas and WebGL programs against the same browser APIs | Browser JS profile |
| B8 | B7 | Qualify the same APIs through Wasm with a generated shim and audit resource lifetimes | Open |
| H29 | W2, G2, H25, H26, H27, H28, C6, C7 | Renew the clean-room compiler audit and verify all target runners | Open |
| R3 | S10, R1, H30, P4, E3, L3, B8 | Qualify the candidate standard library, including the integrated specification and browser APIs | Open |

## Outstanding release gates from the reference profile

### C12 · Unison parity

Depends on C10, C11.

Reproduce every workflow on clean installations with positive, failure and migration cases. Publish the matrix and underlying results. Any missing capability keeps parity open.

### H25 · Bootstrap audit

Depends on H24.

Retain an independent report, repeatable commands, provenance and an explicit trust inventory. Resolve discrepancies and test detection of a changed stage.

### H29 · Independent compiler

Depends on H25, H26, H27, H28, C6, C7.

Reproduce the complete self-build with the final compiler sources. Check six parsers, nine outputs, proof replay, a native daily build and a renewed independent audit of all post-bootstrap changes.

### H31 · 1.0 Independent

Depends on R2, R3.

Rebuild the compiler and candidate library in a clean installation. Verify all six front ends, all nine backends, the audited fixed point and the source implementation inventory before tagging the library.

### R1 · Language candidate

Depends on V4, B6, C10, C11, C12, H29.

Build a mixed package from a clean workspace. Reproduce test and proof receipts and publish a list of trusted components and remaining limitations. Repeat T2 on physical x86-64 Linux with --require-hardware. Retain a separate hardware receipt and compare scalar and Flow results with T2.

### R2 · Language 1.0

Depends on R1 and `prodEvidence`.

No unresolved release blockers. Independently reproduce the candidate on all nine runners. Publish upgrade examples, versioned binaries and conformance reports.

### R3 · Library candidate

Depends on S10, R1, H30, P4, E3.

From an empty workspace, install the pinned kit and run a typed CLI, a file pipeline and a cancellable job on each profile. Review API diffs and reproducibility.

### R4 · Standard library 1.0

Depends on R2, R3, H31 and `prodEvidence`.

Repeat candidate tests using the exact released compiler. Confirm every mandatory module, target and evidence requirement passes. Document optional host rights and versioning.

## Original dependency index

| ID | Prerequisites | Gate | Reference record |
| --- | --- | --- | --- |
| D0 | — | Bootstrap snapshot | Recorded |
| D1 | D0 | Semantic charter | Recorded |
| D2 | D0 | Portable fixtures | Recorded |
| D3 | D0 | Target profiles | Recorded |
| D4 | D1 | Primitive registry | Recorded |
| D5 | D3, D4, V1 | Checked add pilot | Recorded |
| K1 | D4 | Core and evaluator | Recorded |
| K2 | K1 | Total dependent kernel | Recorded |
| K3 | K2 | Usage and erasure | Recorded |
| K4 | K1 | Effects and authority | Recorded |
| K5 | K3, K4 | Flow transitions | Recorded |
| K6 | K5, D2 | Typed program IR | Recorded |
| F1 | D1, D2 | Workspace and names | Recorded |
| F2 | K2, K4, F1 | Shared elaborator | Recorded |
| F3 | F2, K5 | Six dialect parity | Recorded |
| F4 | F3, V3 | Incremental tooling | Recorded |
| V1 | D1, D2 | Obligations and trust | Recorded |
| V2 | K2, V1 | Laws and proof terms | Recorded |
| V3 | K6, V1 | Contracts on IR | Recorded |
| V4 | V2, V3, F3 | Verification audit | Recorded |
| B1 | K6, D5 | Portable lowering | Recorded |
| B2 | D3, K4 | Runtime contracts | Recorded |
| B3 | B1, B2 | Native code generator | Recorded |
| B4 | B1, B2 | Managed lowering | Recorded |
| T1 | B1, B2 | WebAssembly | Recorded |
| T2 | B3 | x86-64 Linux | Recorded |
| T3 | B3 | Arm64 macOS | Recorded |
| T4 | B4 | JVM | Recorded |
| T5 | B4 | CLR | Recorded |
| T6 | B1, B2 | JavaScript | Recorded |
| T7 | T6 | TypeScript | Recorded |
| T8 | B1, B2 | Go | Recorded |
| T9 | B1, B2 | BEAM | Recorded |
| B5 | T1, T2, T3, T4, T5, T6, T7, T8, T9, F3, S1, V3 | Target conformance | Recorded |
| B6 | B5, F4 | Distribution and speed | Recorded |
| S1 | K2 | Core library seed | Recorded |
| S2 | S1 | Exact numbers | Recorded |
| S3 | S1, K5, B2 | Storage and text | Recorded |
| S4 | S3, S2 | Collections | Recorded |
| S5 | S3 | I/O capabilities | Recorded |
| S6 | S4, S5, F1 | Entries and CLI | Recorded |
| S7 | S5 | Scoped tasks | Recorded |
| S8 | S4, S5 | Data interchange | Recorded |
| S9 | S6, S7, S8, V4 | Library law suite | Recorded |
| S10 | S9, B5 | Library portability | Recorded |
| C1 | K1, F2 | Scalar codebase | Recorded |
| C2 | C1, F3, B5 | Six editable views | Recorded |
| C3 | C1, F4 | Session history | Recorded |
| C4 | C2, C3, V3 | Typed scalar holes | Recorded |
| C5 | C2, C3, B6 | Local live shell | Recorded |
| C6 | C2, K6, V4 | Rich code identity | Recorded |
| C7 | C3 | Projects and exchange | Recorded |
| C8 | C4, C6 | Interactive proofs | Recorded |
| C9 | C5 | Runtime attachment | Recorded |
| C10 | C6, C7, C9 | Distributed programs | Recorded |
| C11 | C7, C8, C9 | REPL parity | Recorded |
| C12 | C10, C11 | Unison parity | Open |
| H0 | D5, S1, T6 | Bootstrap subset | Recorded |
| H1 | H0 | Text and bytes | Recorded |
| H2 | H0 | Records and sums | Recorded |
| H3 | H2 | Recursive matching | Recorded |
| H4 | H2 | Generic collections | Recorded |
| H5 | H0, K3 | Escaping closures | Recorded |
| H6 | H2, K5 | Builders and arenas | Recorded |
| H7 | H5, H6 | Heap lifetimes | Recorded |
| H8 | H14, K4 | File and process I/O | Recorded |
| H9 | H1, H3 | Errors and spans | Recorded |
| H10 | H0 | Bits and encoding | Recorded |
| H11 | H0, F1 | Source modules | Recorded |
| H12 | H0 | Large traversals | Recorded |
| H13 | H0 | 0.15 Dogfood | Recorded |
| H14 | H4, H7, H9, H10, H11, H12, H13 | Bootstrap library | Recorded |
| H15 | H14 | Compiler data model | Recorded |
| H16 | H15 | First source parser | Recorded |
| H17 | H16 | Name resolution | Recorded |
| H18 | H17 | Types and effects | Recorded |
| H19 | H18, B1 | Typed lowering | Recorded |
| H20 | H19, T6 | First source emitter | Recorded |
| H21 | H8, H20 | Compiler driver | Recorded |
| H22 | H21 | Stage 1 compiler | Recorded |
| H23 | H22 | 0.20 Self-host | Recorded |
| H24 | H23 | Stage 3 fixed point | Recorded |
| H25 | H24 | Bootstrap audit | Open |
| H26 | H16, F3 | Five more parsers | Recorded |
| H27 | H19, B5 | Eight more emitters | Recorded |
| H28 | H18, V4 | Kernel migration | Recorded |
| H29 | H25, H26, H27, H28, C6, C7 | Independent compiler | Open |
| H30 | H14, H8, S10 | Library migration | Recorded |
| H31 | R2, R3 | 1.0 Independent | Open |
| P1 | F2, V1 | Finite π models | Recorded |
| P2 | P1, H14, S7 | Source channels | Recorded |
| P3 | P1, C8, H28 | Process proofs | Recorded |
| P4 | P2, P3, H27 | Actor portability | Recorded |
| E1 | T1, T6, B1 | Browser modules | Recorded |
| E2 | E1 | Turtle engines | Recorded |
| E3 | E2, F1 | Offline lessons | Recorded |
| R1 | V4, B6, C10, C11, C12, H29 | Language candidate | Open |
| R2 | R1 | Language 1.0 | Open |
| R3 | S10, R1, H30, P4, E3 | Library candidate | Open |
| R4 | R2, R3, H31 | Standard library 1.0 | Open |

## Comparing the reference languages

The [reference inventory](reference/) ties upstream language, standard library
and method names to reproducible inputs. The task graph records testable steps
and their dependencies. A source name alone cannot establish API compatibility.

## Reachable work across three levels

The [current assessment](dialect-frontier.md) starts at `8f403ec`, after
the addition of the paired dialect requirements. Run
`python3 -B tools/levels.py 8f403ec --depth 3 --require-complete`.
The earlier baseline below remains independently reproducible.

Run this from a checkout with the starting commit in its local history.

```sh
python3 -B tools/levels.py 0d9ba35 --depth 3 --require-complete
```

Level one includes every task ready at the starting commit. Level two
assumes the entire first level succeeded for scheduling purposes. Level
three assumes both earlier levels succeeded. Multiple prerequisites use
the latest parent level. The report uses the current graph to distinguish
accepted, ready and blocked work. Successful entry probes never change a
status. The command fails until all 34 original nodes have evidence and
are checked. Use the current HEAD as a new baseline only to start a new
assessment. A new baseline changes which tasks belong to each level.

See the [three-level assessment](three-levels.md) for the baseline,
evidence, limitations and remaining work on each branch.
