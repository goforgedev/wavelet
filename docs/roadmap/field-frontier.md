# Field report follow-up

The [original assessment](field-report.md) froze this pass at 4239d27.
Count a node only when its exit criteria are satisfied. Running its first
test is useful for finding problems even when a prerequisite is unfinished.
The [Explore work](explore.md) entered the graph after this snapshot and
does not change the denominator.

```sh
python3 -B tools/levels.py 4239d27 --depth 3 --require-complete
python3 -B tools/frontier.py --release
```

Both commands should still report incomplete work at this revision.

| Level | Checked | Open | Total |
| --- | ---: | ---: | ---: |
| 1 | 3 | 17 | 20 |
| 2 | 1 | 12 | 13 |
| 3 | 0 | 7 | 7 |

## Checked

* **1 · parallelFormat**. The 32 concurrent runs and 32 mixed run/build
  attempts succeeded. The editor tests cover matching bytes, different
  edits, symlinks and parallel project loads. An uncooperative writer can
  still race the last comparison and rename.
* **1 · browserStartup**. The browser startup tests exercise early exit,
  stderr, permissions, a broken pipe, timeout and a real Chrome launch.
* **1 · tailLowering**. Nine targets passed one million direct tail calls,
  ordered effects, failures, standalone artifacts and linear transfers.
  [Eligibility rules](../targets.md) protect pending cleanup and checks.
  Linux x86-64 ran under emulation.
* **2 · tailPolicy**. [Run the comparison](../../tests/targets/policy/check.py)
  with `--strategy both`. On the measured Apple M5 Max, the counter medians
  were 60.20 ms for slot reuse and 106.30 ms for register re-entry. The
  latter saved eight bytes. Keep the selector in the benchmark and the
  current default in the compiler. No portable speed claim follows.

## Open at level 1

| Nodes | Evidence and remaining work |
| --- | --- |
| `hardware` | Physical Linux x86-64 and independent provenance are required. Run [qualification](../../tools/targets/qualify-linux.sh) there, including the stack and tail suites. |
| `principalTypes` | Two ordered captures passed nine views, nine targets and 17 refusals. General higher-order inference and recursive groups remain. |
| `indexedCoverage`, `proofFlow` | Five vector declarations and 25 receipts passed. The [contended queue](../../tests/verify/flow/README.md) ran 257 budgets. The kernel checks the rank and ID bounds. General indexed coverage and the caller's invariant still need proofs. |
| `bloodEffects`, `idrisQuantities`, `ioCoverage` | The ownership, effects, quantities and browser checks passed. Coverage of interruption, resource classes and backends is incomplete. |
| `referenceDisposition` | The inventory checker passes. Classification and executable evidence are incomplete across the pinned references. |
| `lawHaskell`, `lawRust`, `lawSwift` | The generated closed list model and broken implementation ran through Hspec/Hedgehog, Cargo/Proptest and Swift Testing. Bindings, shrinking, replay and full standalone corpus comparison remain. |
| `iosLibrary`, `androidLibrary` | Swift made 205 calls on the iOS simulator. Kotlin used the generated AAR and a replacement on the host JVM. Android runtime tests, physical devices, broader signatures, ownership, callbacks and cancellation remain. |
| `infraLifecycle`, `portableResources` | Local recovery, rollback and offline plans passed. Complete the resource set and reviewed lifecycle before live qualification. |
| `types`, `law-tools` | Atlas reference and adapter checks passed. Remaining identities, original representations and law migrations stay on the Atlas ledger. |

## Open at level 2

| Nodes | Evidence and remaining work |
| --- | --- |
| `tailTargets` | The physical Linux gate remains. Compare constrained stacks and runtime failure handling across targets. |
| `sourceInduction` | Guarded endpoint proofs replay. General induction, user-written motives and cross-module checking remain. |
| `law` | Keep the standalone compiler through all three native migrations. All 81 syntax pairs passed. Tests that depend on standalone wording now select it explicitly. The default Hegel run caught the broken example. |
| `iosUI`, `androidUI` | Direct app targets are still unavailable. Library invocation alone cannot qualify an app. |
| `host` | Bootstrap, transport and replay tests pass. Account for remaining commands and audit the host authority boundary. |
| `infraAws`, `infraAzure`, `infraGcp` | OpenTofu provider validation and mock plans passed. Live runs need scoped sandboxes, approved regions, cost limits and teardown verification. |
| `contracts`, `geography`, `ingestion` | Atlas entry checks passed, including 845 Rust graph projections and 660 OSIS imports over 66 books. Source parity depends on `types`. |

## Open at level 3

* `graph` and `wire` require the underlying Atlas contracts. Graph also
  depends on geography and ingestion. The comparison includes a Rust
  mention scan, identity merges and SQLite corruption controls. The wire
  test passed offline recovery, deferred loading, fonts and delayed credits.
  All seven Atlas entry checks used the private checkout at dd06af2ff and
  its installed beta.15 compiler.
* `language1` joins effects, quantities, I/O, inference, proof, reference
  classification, induction and bounded-stack qualification.
* `lawOne` requires the migrated compiler and clean paired installation.
* `operational1` and `sdk` require the host audit. The doctor, release
  refusal and Go tests cover only a subset of distribution and library work.
* `cloud1` requires all three providers to qualify against live resources.

## Rebuild

With the published beta.15 compiler as the seed, the bootstrap and a
further self-rebuild produced identical bytes. The development compiler
SHA-256 was `a04cd9f46faeb6c1b4ae6109c4fb123cbd8014cb05da6ecfc4e94a586a72f13c`.
This is a source verification record. No npm release was made in this pass.

```sh
out=$(mktemp -d)
export WVL_STDLIB="$PWD/stdlib"
bash tools/convert/from-beta15.sh "$SEED" "$out/wvl"
"$out/wvl" rebuild -o "$out/again"
cmp "$out/wvl" "$out/again"
python3 -B tools/frontier.py --wvl "$out/wvl" --start \
  browserStartup parallelFormat tailLowering lawHaskell lawSwift lawRust
```
