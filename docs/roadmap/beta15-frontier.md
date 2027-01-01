# Wavelet and LawSpec after beta.15

The starting graph is [3f14c8c](https://github.com/goforgedev/wavelet/commit/3f14c8c).
The [previous assessment](three-levels.md) ended with these 25 open nodes.
A passing entry test exercises a defined subset of a node. The completion
check still requires the entire exit condition and all dependencies.

| Depth | Entry checks | Open nodes |
| --- | --- | --- |
| 1 | 11 passed, physical hardware refused this host | 12 |
| 2 | 9 passed | 9 |
| 3 | 4 passed | 4 |

## What ran

1. **Foundations.** The host, effect, quantity, ownership, inference,
   standalone LawSpec and reference checks ran, together with both
   infrastructure starters and both Atlas foundation checks. The Linux
   qualification script rejected the Arm64 host. An emulated target
   result cannot substitute for that check.
2. **Consumers.** The language integration, operational, SDK, AWS, Google
   Cloud, Azure, contracts, ingestion and geography entry tests passed.
   Provider tests used offline validation. No cloud account was changed.
3. **Applications and distribution.** The graph, wire and cloud integration
   entry tests passed. The library runner verified all six groups against
   its expected module lists. Text covered 14 modules, scalar 13, streams
   8, archives 9, binary 5 and service 12.

The first 24 probes ran from the frozen tree with its development compiler
and the private Atlas checkout. The 61-module library pass used the updated
library tree and the compiler with the record-field correction. The
separate checks below cover changes made after the baseline.

## Source changes and tests

| Area | Reproduce | Boundary |
| --- | --- | --- |
| Spec conversion | `bash tests/lawspec/dialects/unit.sh wvl` | Nine views. Grouping in case arms, record fields, adjacent triple-quoted values and a quantifier followed by a conjunction. |
| Scalar inference | `bash tests/inference/partial.sh wvl` | A pure partial application can share a captured argument and independently instantiate remaining scalar inputs. Higher-rank polymorphism stays open. |
| Law templates | [Currying checks](../../tests/lawspec/currying/README.md) | Typed first-order arrows and closed prefixes. The standalone corpus still has unsupported constructs. |
| Match results | [Matching checks](../../tests/lawspec/matching/README.md) | Four quantified properties on JS and Chrome. Contextual inference only inspects up to 256 tokens. |
| HTTP ownership | `python3 tests/resources/reply/check.py wvl` | One-use replies on the Node host. Arbitrary foreign implementations remain trusted. |
| Headers | `bash tests/library/check.sh wvl --headers` | Go HTTP and MIME behavior on the tested operations. The owned sender supports Allow. |
| Resource exports | `python3 tests/cloud/scope.py wvl --mirror "$TF_PLUGIN_CACHE_DIR"` | Local state isolation and destination guards on exported plans. Live identity, deployment, rollback, billing and remote state remain open. |

The Atlas changes live in the private application repository. Its
implementation ledger tracks Rust and F# sources independently from
LawSpec conversion. The red-letter tests replay markup through graph
projection and emphasis admission. They do not cover every importer
or the full live application.

## Verify status

Run these from a checkout containing the baseline commit.

```sh
python3 -B tools/levels.py 3f14c8c --depth 3 --require-complete
python3 -B tools/frontier.py --release
```

Both commands must continue to report the unresolved gates. No production
gate is closed by a syntax projection, a partial reference test, or a
provider mock. The two external prerequisites are an actual x86-64 Linux
runner and authorized cloud sandboxes with billing limits. The other
implementation and qualification gaps remain engineering work.
