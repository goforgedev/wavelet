# Read the same specification in nine syntaxes

Start with [Python](py/atlas.py.lawspec). The historical calendar skips year
zero, so the year after 1 BC is AD 1. Two territories can share a single
year at the edge of a time window. The example adapts the calendar and
interval laws of Atlas named_ranges at V1-PERF 4a292bae7. It supplies local
definitions for two original binding obligations.

Compare the same law in [canonical LawSpec](canonical/atlas.lawspec),
[Java](java/atlas.java.lawspec), [Rust](rs/atlas.rs.lawspec), [ML](ml/atlas.ml.lawspec),
[Elixir](ex/atlas.ex.lawspec), [Lisp](lisp/atlas.lisp.lawspec),
[Logo](logo/atlas.logo.lawspec) and [the law view](law/atlas.law.lawspec).
These are specification files. They share LawSpec expressions, refinements,
case analysis, generator semantics and application syntax. The dialects
choose the spelling of blocks, parameters, operators and comments.

[Parcel labels](py/parcels.py.lawspec) shows the two surrounding laws
and three examples inside their descriptions. An `example` fence runs
as its own case. Fences use the same LawSpec input and `expect` expressions
in every view. Escape quotation marks in a description as `\"`. The
[Hegel test](../../../tests/property/descriptions.sh) changes a quoted
expectation, captures the failing case and replays it independently.
This subset handles physical lines, escaped line breaks, tabs, carriage
returns, backslashes and double quotes. Unsupported escapes and malformed
examples stop checking. A symbolic template checks its examples during
declaration without registering additional standalone cases.

[Reusable laws](py/short.py.lawspec) give a law and function the same
short name. An ordinary call selects the function. `apply law` selects
the local law. Try lowering the upper bound in `inside` to break the
applied property at its boundary. The example named `edge` checks that
boundary even when a random sample misses it.

The [catalog review](py/review.py.lawspec) tracks a law by ID and owner.
The labels precede the sections. A rationale and quoted references survive
conversion. These fields do not change which values get tested. Try the
[false claim](py/negative/label.py.lawspec) to see that labeling it
`PROVED` cannot make it pass. Linked references are still unsupported.

[Phrase names](py/phrases.py.lawspec) distinguish an ordinary identifier
from a multiword name. The function `flipValue` preserves a Boolean.
The phrase `"|flip value|` negates it. A second phrase, `"|反転|`, calls the
first. The vertical bars belong to the name syntax. Quoted text literals
keep their usual meaning. Generated Wavelet wrappers for these functions
start with `specPhrase` and encode the UTF-8 bytes as decimal components.
The [test](../../../tests/lawspec/dialects/check.py) replaces the inner
call with `flipValue` and checks that the law fails in every view.

The formatter can preserve wrapper declarations, exports and asynchronous
adapters in a converted specification. Those declarations still need
support in the execution engine.

The [finish selector](py/choice.py.lawspec) illustrates finite existential
checks. For every selected finish, at least one other finish must remain
after excluding brass. LawSpec checks the witness predicate for each
permitted constructor until one succeeds. Absence requires every candidate
to fail. A filter that excludes all candidates satisfies the absence
claim. The outer `forall` still uses generated trials. Witness domains
are currently Bool and enumerations without payloads. An unbounded or
unsupported domain produces an error.

## Run the examples

Run from the repository root using the matching package pair.

```sh
v=examples/lawspec/views/py
lawspec test "$v/atlas.py.lawspec" --engine standalone
lawspec prove "$v/volume.py.lawspec"
lawspec test "$v/project/application.py.lawspec" --units "$v/project"
lawspec test "$v/counter.py.lawspec" --bindings tests/lawspec/units/counter.rs.wvl
lawspec test "$v/grants.py.lawspec" --bindings tests/resources/workers/bindings.rs.wvl \
  --bindings stdlib/resources/worker_grants.rs.wvl --engine standalone
lawspec generate "$v/rules.py.lawspec" --module LawRules
```

| Example | What to inspect |
| --- | --- |
| [Pure functions](py/named.py.lawspec) | Identity, inverse, guards and algebraic laws |
| [Collections](py/data.py.lawspec) | Variants, records, lists and equality |
| [Refinements](py/ordered.py.lawspec) | A field constrained by a sibling, with a nested list guard |
| [Compiler rules](py/rules.py.lawspec) | These rules regenerate the library used by the compiler |
| [Workers](py/grants.py.lawspec) | A revoked or stale grant cannot read a snapshot |
| [Pool](py/pool.py.lawspec) | Handle lifetimes and stale receipts with [bindings](../../../tests/resources/pool/bindings.rs.wvl) |
| [Admission](py/admission.py.lawspec) | Debit and insert in a transaction with [crash and retry checks](../../../tests/resources/outbox/check.sh) |
| [Deliberate failure](py/negative/threshold.py.lawspec) | Hegel shrinks an invalid upper bound to seven |

To reproduce the failure, install the Hegel client locally and run the
following. The command must fail. Use the blob from its output with
`WVL_LAW=lawCase1 WVL_REPLAY="$blob"` on the same command.

```sh
npm install --save-dev --save-exact @hegeldev/hegel@0.6.11
lawspec hegel examples/lawspec/views/py/negative/threshold.py.lawspec
```

## Compare the implementation language

[Seats](../../../tests/convert/examples/py/seats.py.wvl) uses a named stream,
a linear batch, a borrowed view and two checked postconditions.
[Index](../../../tests/convert/examples/py/index.py.wvl) constructs a
dependent kernel term. [Report](../../../tests/convert/examples/py/report.py.wvl)
queries SQLite through a typed host. The [transaction example](../../../tests/resources/transactions/README.md)
shows borrowing, cancellation, rollback and retirement. See the
[flow checks](../../../tests/resources/callbacks/check.sh) for legal and
rejected branch-sensitive uses of authority. The corresponding Wavelet
views run under [the 49-pair test](../../../tests/convert/matrix.mjs).

General source-level dependent types, arbitrary static refinements and
exhaustive capability coverage remain open. See the [current guarantees](../../../docs/guarantees.md).
