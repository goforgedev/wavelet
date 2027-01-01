# Development after beta.13

The [published compiler and LawSpec](beta13.md) are pinned to the release
tag. The compiler changes below require a rebuild of the current tree.
Atlas uses the two exact public beta.13 packages.

## Results and remaining work

| Area | Observed behavior | Remaining acceptance work |
| --- | --- | --- |
| Pool ownership | [Nine callbacks](../../tests/resources/portable/chains.sh) preserved the old receipt and the next generation on all nine targets. Reversing the reads changed 102 to 201. A false intermediate guard trapped. The oversized input failed scalar compilation. | [Composite histories and public receipt traces](../beta13/resource.md#pool-history-across-helpers-after-beta13) now pass on all nine. General record map keys and unbounded frames remain open. |
| LawSpec | [Conversion](../../tests/lawspec/dialects/check.py) restored set literals, typed mailboxes and selected model declarations. Eleven recovered inputs passed every eight-by-eight conversion, giving 704 comparisons. | Model and mailbox execution are explicitly refused. Resource acquisition and embedded harness directives still block conversion. |
| Wavelet views | [All 49 pairs](../../tests/convert/check.sh) executed and preserved the vector and SQLite checks. Missing grants, false proofs and double use failed. | [Regeneration](../../tests/views/regenerate.sh) now checks all 21 sources and byte-identical bootstraps. |
| Native testing | [Layout](../../tests/property/direct/layout.sh) and [direct execution](../../tests/property/direct/check.sh) covered five native layouts, adverse widths and shrinking with replay. | General opaque handles, multiple structured laws and larger domains. |
| Types, proofs and host | [Scalar inference](../../tests/targets/scalars.sh), [nominal JS identity](../../tests/browser/checked/check.sh), [live exports](../../tests/targets/live/check.sh), [affine proof replay](../../tests/verify/affine.sh), [seed integrity](../../tests/host/bootstrap.sh) and [authority inventory](../../tests/resources/inventory/check.sh) passed. | [Closed type constraints](../../tests/targets/constrained.sh) and [data transfers](../../tests/browser/checked/transfer.mjs) now pass. General dependent families and complete I/O coverage remain open. |
| Hardware | The ninth target used Podman emulation. The [physical host check](../../tools/targets/qualify-linux.sh) refused the Arm64 development machine. | Run the native checks on x86-64 Linux with physical machine provenance. Virtualization detection alone cannot establish that provenance. |

The standalone corpus at `7f8df8192dd8368255819eddd1c7530644c8160b`
improved from 286 to 301 accepted paths out of 424. Counting distinct
inputs gives 175 of 253, up from 164. The previously accepted inputs
still passed. Some rejected files are deliberate negative tests. To repeat
the conversion comparison, use the standalone checkout and executables
for the public and rebuilt versions.

```sh
python3 -B tools/parity/lawspec.py "$REFERENCE" "$RELEASE" > before.tsv
python3 -B tools/parity/lawspec.py "$REFERENCE" "$WVL" \
  --baseline before.tsv > after.tsv
```

## Private Atlas port

The original work graph had two starting streams and twenty downstream
streams. Mapperino depended on the map, making 21 downstream checks.
The private branch at `a8c53ea15` also includes separate checks for
geographic closure and mention lookup. The 25 entry checks passed in
batches. To reproduce them, run these commands from the Atlas checkout.

```sh
npm --prefix wavelet ci --ignore-scripts
node wavelet/parity/audit/start.mjs --all
python3 -B wavelet/parity/audit/ledger.py --plan
python3 -B wavelet/parity/audit/ledger.py --require-complete
```

The final command still fails. Of 1,766 pinned Rust and F# paths,
14 have complete evidence, 87 are partial and 1,665 are pending.
Keep the full acceptance dependencies in the graph. Browser checks use
a private snapshot. The service test uses five disposable sections.
The shared locks, authoritative graph, deployment and reference fixtures
remain unchanged. Neither owner participation nor an external review
is needed to run the independent checks.

The closure comparison included 3,756 graphs. Of 17 pinned laws, eleven
ran and six only passed checking. Supplied-name matching covered 105 merge
pairs and 88 queried identities. It still needs graph-wide collection
and served rendering. All eight CLI error laws ran. The original Rust
implementation matched 32 observations. The saved-exploration example
matched both lines of an archived compatibility run.
