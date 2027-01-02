# From the beta.7 field report to acceptance tests

The report used npm beta.7 on WSL2, x86-64 Linux and Node 26.15.1.
Rechecks used npm beta.15 (804c93f), Node 26.8.1 and Apple Silicon.
The Linux rerun used emulation. The [graph](frontier.json) records the
dependencies. Each command below checks an entry condition only.

| Report | Observation on beta.15 | Acceptance |
| --- | --- | --- |
| 1 | `formatted` returned 42. [Replay](../../tests/lawspec/views_format.rs.wvl) already uses `logical(text)`. | `fieldReplay` checks idempotence and replay of six programs in seven renderings. |
| 2 | 100,000 direct calls exhausted JS and Wasm stacks. Arm64 macOS reported SIGSEGV. The emulated Linux guest reported signal 11 and required cleanup. Go returned 100000. | `tailLowering` then `tailTargets`. Keep physical Linux qualification separate. |
| 3 | 13 failures in 32 concurrent runs, during resolution or formatting. A separate mixed run/build trial lost 9 of 32. Rates vary with scheduling. | `parallelFormat` must accept only the exact expected formatted bytes as a concurrent success. |
| 4 | An immediately exiting browser lost its stderr and timed out at Target.createTarget. The original Node EPIPE was not reproduced on macOS. | `browserStartup` requires a prompt Wavelet diagnostic including the browser message. |
| 5 | The reported two-argument append law passed 512 JS trials at seed 42. A wrong base case failed, and recursion on the unmodified input was rejected. | `fieldReplay` covers this structural descent rule. General recursion remains a separate question. |
| 6 | The legacy files still fail. The [proof](../../examples/proof/README.md) and [induction](../../examples/induction/README.md) notes show supported commands. | `proofExamples` checks both source declarations, both closed kernel terms and a false claim. The stream equivalence remains outside this fragment. |

Run from the checkout with an absolute compiler path.

```sh
python3 -B tools/frontier.py --wvl "$WVL" --start fieldReplay proofExamples
python3 -B tools/frontier.py --wvl "$WVL" --start parallelFormat browserStartup
bash tests/field/tail.sh "$WVL" js wasm go
python3 -B tests/field/targets.py "$WVL"
```

## Compiler reliability

For concurrent writes, compare the original snapshot, the expected canonical
bytes and the latest bytes at both resolution and replacement. If another
writer produced exactly the canonical result, reuse it. Refuse a different
edit or file replacement and preserve it. Never restore stale bytes over a
newer edit during rollback. Retain automatic formatting on disk. Add forced
interleavings for imports, projects, stale edits and rollback before closing.

For direct self calls in tail position, evaluate arguments once, left to
right, into temporaries before rebinding. Preserve checks on every logical
call, including deferred postconditions and owned-resource cleanup. Do not
discard a pending continuation. Compare a loop back edge with a native
frame-reuse jump where these produce different code. A compiler can emit
the same instructions for both. Benchmark fixed inputs, toolchain versions,
peak stack, code size and throughput before making a selector public.
`tailPolicy` tracks that experiment separately. Bounded stack use remains a
requirement regardless of the faster implementation.

## Proof milestones

1. `indexedCoverage` starts with a nonempty vector head and append.
   [GoPlus matching](https://github.com/brain-fuel/goplus/blob/78407b0bf6f0ef551b552cc60585bf983c54b721/features/dependent/impossible.feature)
   and [total functions](https://github.com/brain-fuel/goplus/blob/78407b0bf6f0ef551b552cc60585bf983c54b721/features/dependent/total.feature)
   give concrete positive and negative cases. Use [Agda coverage](https://agda.readthedocs.io/en/latest/language/coverage-checking.html)
   and [termination](https://agda.readthedocs.io/en/latest/language/termination-checking.html)
   to separate unreachable constructors from missing branches. This GoPlus
   is distinct from XGo in the standard library inventory.
2. `sourceInduction` requires authors to express the motive and prove both
   cases through the npm CLI. Compare [Rune induction](https://github.com/brain-fuel/rune/blob/6a72d748f3a52b5fc05affb952c73aeb6c979810/lessons/06-data-and-induction.md),
   [Idris 2 quantities](https://idris2.readthedocs.io/en/latest/tutorial/multiplicities.html)
   and [Lean kernel checking](https://lean-lang.org/doc/reference/latest/Elaboration-and-Compilation/).
   Record the checked term, claim, dependencies and assumptions. Following
   [Rune's cache design](https://github.com/brain-fuel/rune/blob/6a72d748f3a52b5fc05affb952c73aeb6c979810/ref_docs/rune-proof-cache-semantics.md),
   changing an imported definition must prevent reuse for the changed
   claim. Demonstrate erasure and reject runtime reads of proof-only data.
3. `proofFlow` can proceed independently. Use [Ada/SPARK contracts](https://docs.adacore.com/spark2014-docs/html/ug/en/source/how_to_write_subprogram_contracts.html)
   and [loop assertions](https://docs.adacore.com/spark2014-docs/html/ug/en/source/assertion_pragmas.html)
   on a lease loop. Check initialization, preservation, bounds, termination
   and release on each exit. Distinguish unproved conditions, replayable
   counterexamples, trusted solver answers and independently checked terms.

## LawSpec migration and mobile delivery

Use standalone 0.37.0 at `155ca7db33154c2719d0616c417d6be0292adfc5`
as the initial comparison, including its target guides and acceptance
mutants. Check later additions before migration. Run Haskell with Stack,
Hspec and Hedgehog, Rust with Cargo and Proptest, and Swift with SwiftPM
and Swift Testing. Direct [Rust Hegel](../hegel.md) coverage is useful
independent evidence. Beta.15 refuses all three direct generation requests.
Each target must pass its native comparison before L3 and LawSpec 1.0.
Retire the standalone distribution only after consumer migration and
rollback checks. Preserve the standalone implementation as a reference.

The iOS library must run inside a Swift app, and the Android library inside
a Kotlin app. Each then needs a complete native Wavelet UI application,
including lifecycle, accessibility and real device checks. The first
[probes](../../tests/field/targets.py) measure target admission only.
Beta.15 rejects both build targets. These product milestones have no
assigned shipment date.
