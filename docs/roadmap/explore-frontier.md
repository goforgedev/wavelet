# Three levels including Wavelet Explore

The baseline is [a1fd752](https://github.com/goforgedev/wavelet/commit/a1fd752).
Freezing membership keeps a join in the first level where all its inputs
could be ready. Each node counts once. The [graph](frontier.json) records
prerequisites, test paths, acceptance criteria and evidence.

| Level | Accepted | Open | Total |
| --- | ---: | ---: | ---: |
| 1 | 5 | 19 | 24 |
| 2 | 1 | 15 | 16 |
| 3 | 0 | 7 | 7 |
| All | 6 | 41 | 47 |

All 47 have entry results. After fixing nondeterministic iOS packaging,
44 passed their entry checks. Three still fail on this machine. The
physical Linux check rejects macOS and both direct mobile UI build
commands reject the target. Checks for blocked work can exercise a
component against a fixture, a library or an earlier implementation.
Only the six rows marked **Accepted** below satisfy their exit criteria.

## Level 1

| Node | Result and next requirement |
| --- | --- |
| `exploreSource` | **Accepted**. Both tracks, original licenses, 12 recorded programs with answers, drawings and ordered traces, and saved work build in isolation. |
| `browserFiles` | **Accepted**. Chromium and WebKit exercised gesture grants, bounded reads, bad UTF-8, cancellation, downloads, PNGs and disposal. |
| `editor` | **Accepted**. Multiline indentation, reverse selection, Unicode, undo, composition, paste and focus escape ran in both browsers. |
| `browserLaunch` | **Accepted**. Tested an opt-in, single-use grant tied to one live loopback origin, failed launches and timeout. |
| `httpServer` | **Accepted** for [typed local sites](../local-sites.md). Binary data, HEAD, streaming, backpressure, disconnect, cancellation, shutdown, address reuse and six invalid ownership programs checked. |
| `logoRuntime` | 42 runs matched 8,921 actions, 4,002 segments and 48 final pens. Wavelet web output passed scheduling and RNG mutations. Native Wavelet Wasm rejects `host_f`. The [dialect limits](../../tests/explore/logo/README.md) also remain. |
| `hardware` | Run [qualification](../../tools/targets/qualify-linux.sh) on independent physical x86-64 Linux with machine provenance. Emulation is development evidence. |
| `iosLibrary`, `androidLibrary` | Two XCFramework builds now order the same slices identically. Swift made 205 simulator calls. Kotlin used a Wavelet AAR on the JVM. Test broader signatures, callbacks, cancellation, ownership, Android runtime and devices. |
| `bloodEffects`, `ioCoverage`, `idrisQuantities` | Commit, decline, interrupt and cancel paths passed. Two effect mutations and 11 invalid programs failed. Audit outstanding resource classes, interruption, quantities and backend coverage. |
| `principalTypes`, `indexedCoverage`, `proofFlow` | Inference, vector receipts and queue bounds passed their suites. Higher-order inference, recursive groups, general index coverage and the stateful caller invariant remain. |
| `host` | Bootstrap and replay passed. Finish command migration and audit which host operations each command can request. |
| `referenceDisposition` | [Go comparison and sorting](../parity/ordering.md) adds 5,000 comparisons. Eleven operations have partial matches and ten are missing from the profile. Classification of the full pinned inventory remains open. |
| `infraLifecycle`, `portableResources` | SQLite recovery, 20 concurrent retries, scoped rollback, review refusal and worker restart passed. Finish resource coverage, import, drift and live recovery. |
| `lawHaskell`, `lawRust`, `lawSwift` | Native generated list cases and broken implementations ran. Compare the full standalone corpus, including bindings, tables, shrinking and replay, before migration. |
| `types`, `law-tools` | Atlas dd06af2ff passed chronology and migration entry tests. Identity, vocabulary, diagnostics, formats and adapter coverage remain. |

## Level 2

| Node | Result and next requirement |
| --- | --- |
| `exploreServer` | **Accepted**. The Wavelet command and routes ran after an offline install with only Node on PATH. Tested port zero, bad arguments, conflicts, optional opening, shutdown and reuse. |
| `exploreLessons`, `exploreControls` | Wavelet supplies the guides, starter programs, solutions, trial transitions and draft checks. The [browser tests](../../tests/explore/browser.cjs) exercise all three engines. Port remaining event, animation, file, drawing and execution orchestration. The runtime gate also blocks lesson acceptance. |
| `tailTargets` | The million-call suite and standalone artifacts ran on nine targets including emulated Linux. Repeat on qualified hardware. |
| `sourceInduction` | Compiler, grammar and LawSpec copy lengths replayed. General motives, module boundaries and indexed coverage remain. |
| `iosUI`, `androidUI` | The [SwiftUI consumer](../../tests/mobile/ios/check.sh) passed interaction, recovery and relaunch on a simulator. The [Kotlin consumer](../../tests/mobile/android-app/check.sh) produced identical DEX twice and a verified test-signed APK. Neither UI is written in Wavelet. |
| `law` | The 81 conversion pairs and workflow probes passed. Keep the reference implementation until all three migrations pass. |
| `infraAws`, `infraAzure`, `infraGcp` | OpenTofu checked all three schemas, mock plans and wrong destinations. No live resources were created. Exercise reviewed changes and teardown in isolated environments. |
| `sdk`, `operational1` | A local release rehearsal at 2fd0ffb passed bootstrap, packaged tests, install and archive separation. Finish cross-platform qualification, provenance, ABI and endurance gates. |
| `contracts`, `geography`, `ingestion` | Atlas entry checks passed. Extend differential evidence for wire vocabulary, geometry, provenance, counts and rejected records. |

## Level 3

| Node | Result and next requirement |
| --- | --- |
| `exploreLaws` | Production trial, interpreter, storage and route laws caught broken transitions, scheduling, randomness, draft handling and MIME selection. Finish control and lifetime laws and replay after their dependencies pass. |
| `commonLibrary` | The full library runner verified 61 modules and checked 176 public paths. Qualify all 21 workloads on applicable targets from clean installs. |
| `language1`, `lawOne`, `cloud1` | Entry checks ran. Language and proof coverage, three native migrations and three live provider qualifications remain required. |
| `graph`, `wire` | Atlas snapshot checks passed. Complete persisted graph rebuild, index and query comparisons, decoding, cache and stale-response cases. |

## Reproduction

Use a compiler rebuilt from the checkout and the [Explore setup](explore.md).
The first two commands deliberately exit nonzero while gates remain.

```sh
python3 -B tools/levels.py a1fd752 --depth 3 --require-complete
python3 -B tools/frontier.py --release
python3 -B tools/frontier.py --starts
python3 -B tools/frontier.py --wvl "$WVL" --start exploreLaws logoRuntime
python3 -B tools/frontier.py --atlas "$ATLAS" --start \
  types law-tools contracts geography ingestion graph wire
```

Physical qualification requires access to the Linux runner and test
devices. Android packaging uses API 36 and Build Tools 36.0.0 through
`ANDROID_HOME`. The development machine had no Android emulator image
or attached device. Cloud runs require selected sandbox profiles, regions,
cost ceilings and approval for the reviewed changes. No secrets belong in
the graph. The Atlas checks have no new dependency on Donovan.
