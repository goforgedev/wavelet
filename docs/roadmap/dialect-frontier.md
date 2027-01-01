# Source dialects and the next three dependency levels

The starting graph is [8f403ec](https://github.com/goforgedev/wavelet/tree/8f403ecff9e62e6677804aa27875c03cfdeb9eb8).
It includes the 25 remaining tasks from the [prior assessment](three-levels.md)
and five new tasks. All parents must clear before a dependent task can close.
New requests made after that snapshot are tracked separately.

| Level | Checked | Ready | Waiting |
| --- | ---: | ---: | ---: |
| 1 | 3 of 15 | 12 | 0 |
| 2 | 1 of 10 | 0 | 9 |
| 3 | 1 of 5 | 0 | 4 |

Run the following checks in a full checkout. Both strict checks still fail.
The first reports 25 remaining tasks. The second reports the 19 production
gates across the full graph, which includes additional dependencies.

```sh
python3 -B tools/levels.py 8f403ec --depth 3 --require-complete
python3 -B tools/frontier.py --release
```

## Evidence for completed requirements

[The paired examples](../dialects.md) exercise one implementation and one
specification in each of nine views. These features follow
[beta.14](beta14.md) and require a development build.

| Level | Task | Verification |
| --- | --- | --- |
| 1 | basicSource | Bare `.wvl` and `.law.wvl` execute grouped parameters. Legacy `fn` source and a leading comment survive migration. |
| 1 | javaSource | Typed static methods, generics, checked returns, Wasm execution and a mixed Java-style and plain module pass. Three malformed sources fail before output. |
| 1 | lawSpellings | 31 specifications per spelling, 81 ordered conversions, real bindings, false laws and proofs. Both the canonical and Java-style inputs produced identical Hegel JVM projects. The Java mutation shrank to 7 and replayed without Node. |
| 2 | pairedConversion | 81 Wavelet and 81 LawSpec pairs preserve comments and canonical results. The larger Wavelet matrix runs every converted seat calculation and checks grants, double consumption, vector evidence and SQLite. |
| 3 | pairedProjects | Nine program and specification pairs detect an erroneous year zero. Both plain and Java-style infrastructure manifests pass local checks. |

After this baseline, the [grouped bindings test](../../tests/lawspec/lets/check.py)
checks references, shadowing, conditions, comments and scope boundaries.
The [program tests](../../tests/views/grouped.sh) exercise grouped locals.
Across 14 existing specifications the generated Wavelet files matched the
earlier nested forms byte for byte. Each of nine spellings passed five
pool laws with seed 42 and count 512. Each rejected a broken implementation
that lets an expired generation release the current holder.

## Open work

Entry tests are regression checks. Their success alone cannot qualify a
platform, close a source inventory or prove general language support. See
[the dependency graph](frontier.json) for each exit condition and test path.

| Level | Open tasks | Evidence and next dependency |
| --- | --- | --- |
| 1 | hardware | This Arm host was refused. Run the target suite on physical x86-64 Linux with provenance. |
| 1 | host | Pinned bootstrap and command checks passed. Reduce filesystem and process authority and finish the remaining host audit. |
| 1 | law | Standalone shrinking now excludes undefined candidates. At seed 42 the zero-overflow example shrank to -1 in 32 probes. Originally undefined trials stay incomplete. Remaining reader, reporting and adapter parity is open. |
| 1 | bloodEffects, idrisQuantities, ioCoverage, principalTypes | Worker failure paths, SQL ownership, 1,800 Idris observations and scalar inference pass in bounded profiles. Effect polymorphism, erased and dependent patterns, all host I/O and principal inference remain open. |
| 1 | referenceDisposition | The UTF-8 supplement adds 38,853 Go comparisons and six laws. The combined ledger still has 87 partial reference mappings and 7,782 entries outside them. |
| 1 | portableResources, infraLifecycle | Local and offline checks pass. Storage, database, network, identity and service resources and reviewed remote lifecycle actions remain open. |
| 1 | types, law-tools | Atlas 17bd7b8a9 adds chronology and its original 47 laws. There are 139 open type rows and 90 open tooling rows. |
| 2 | contracts, geography, ingestion | Atlas added provenance and exact error responses on offline fixtures. All three tasks require the remaining type work. |
| 2 | infraAws, infraGcp, infraAzure | Each requires both infrastructure gates above and a designated account, spend limit and authorization to provision and remove resources. No live cloud run. |
| 2 | language1, operational1, sdk | Complete the remaining type, reference, I/O and effect checks, the host audit, signed distribution and platform qualification. |
| 3 | graph, wire | Graph requires contracts, geography and ingestion. Wire requires contracts. The private Atlas ledger has 41 implemented, 81 partial and 1,644 pending files. |
| 3 | commonLibrary | Requires SDK and I/O coverage. The new byte-window comparisons cover JS. Distribution and cross-target qualification remain open. |
| 3 | cloud1 | Requires all three provider qualifications and comparable live workloads. |
