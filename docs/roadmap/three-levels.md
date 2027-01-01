# Three levels from 0d9ba35

This assessment freezes the [graph](frontier.json) at
`0d9ba35e1bc464059f0831210a5b15d05277e034`. A task belongs to the
first level at which **all** its parents could be complete. Independent
entry checks can run earlier. They exercise a subset of the acceptance
criteria. For example, verifying a schema offline cannot qualify a live
deployment.

| Level | Total | Checked | Ready | Waiting for prerequisites |
| --- | ---: | ---: | ---: | ---: |
| 1 | 21 | 9 | 12 | 0 |
| 2 | 9 | 0 | 0 | 9 |
| 3 | 4 | 0 | 0 | 4 |

All 34 entry checks ran during development. The physical hardware check
refused the Arm64 host. The other 33 entry checks passed. The strict
three-level check still fails with 25 remaining. Across the entire
production graph, 19 gates remain open. Atlas has separate exit criteria.

## Level one

| Task | Result | Bound or next requirement |
| --- | --- | --- |
| bloodEffects | [Worker cancellation and generation reuse](../effects.md) passed | Add effect variables, resumptions and checked regions. |
| foreignWorkloads | Checked | Go and Node containers exchanged v1 and v2 messages with the same local broker. Scoped access and denied operations were exercised. |
| generalProof | Checked | [Independent affine intervals and indexed choices](../finite-proofs.md#two-independent-signed-intervals) extend the existing proof fragments. Arbitrary indexed declarations remain outside them. |
| hardware | External dependency | Run on physical x86-64 Linux with provenance. Emulation covers development only. |
| host | Bootstrap and command checks passed | The Node transport retains process and filesystem authority. Legacy command coverage and V4 replay remain incomplete. |
| idrisQuantities | [1,800 Idris comparisons](../quantities.md) passed on three variants | General erased source binders, dependent patterns and totality checks remain open. |
| infraLifecycle | [Reviewed local additions](../infrastructure.md#review-a-local-change), locks, retries and rollback passed | Add reviewed remote plans, state import, drift detection, recovery and scoped teardown. |
| ioCoverage | Surface inventory and failure checks passed | Worker reads now require TaskData. Remaining raw host effects still need enforcement. Inventory alone cannot establish isolation. |
| lambdaCore | Checked | [Pure reduction and ownership](../lambda.md) covered nine targets. General closure execution was checked on JS and web. |
| law | [Single-constructor equality](../../tests/lawspec/singleton/check.sh) passed | Finish standalone runtime and reporting parity. |
| law-tools | Reference formats and worker plan comparisons passed | Complete the independent adapter and diagnostic inventory. |
| leanEvidence | Checked | [Lean, leanchecker and Nanoda](../lean.md) checked the translated fragment. Automation runs in Lean. |
| otpElixir | Checked | [Mix release and BEAM recovery](../otp.md) exercised real Erlang and Elixir consumers. |
| phaseEffects | Checked | [Local messaging grants](../infrastructure.md) exercised expiry, rotation and isolation. Provider policy exports passed offline validation. |
| piCore | Checked | [Bounded traces](../pi.md) covered 96 direct and 720 relayed schedules, handoff and cancellation. |
| portableResources | Restart, idempotent retry and atomic queue delivery passed | Add independently deployable network, identity, storage, database, secret, schedule, function and service resources. |
| principalTypes | [Scalar inference](../inference.md) passed cross-module tests | Matching function choices generalize. Other let expressions and higher-order interfaces remain open. |
| rattleRefinement | Checked | [Scalar refinement replay](../refinements.md) compared nine lowerings and a Go foreign call with explicit unsupported-target refusals. |
| referenceDisposition | [87 partial mappings](reference/library-coverage.tsv) | 7,782 entries outside this mapping still need review. |
| types | Atlas corpus containers and type comparisons passed | 140 source rows remain open in the type workstream. |
| unisonPlacement | Checked | [Content-identified placement](../placement.md) transferred compiled dependencies among local VMs and isolated guests. |

## Level two

| Task | Entry evidence | Required before acceptance |
| --- | --- | --- |
| contracts | Original naming laws, generator diagnostics, summary decoder and 512 exact Rust and F# date encodings | Complete types, remaining wire schemas and client vocabulary. |
| geography | 416 interactive records and 44,388 polygon edges | Complete types, partition, hole, identifier and stop geometry checks. |
| infraAws | OpenTofu export and validation | Complete lifecycle and resources, then qualify ECS and EC2. |
| infraAzure | OpenTofu export and validation | Complete lifecycle and resources, then qualify AKS and workload identity. |
| infraGcp | OpenTofu export and validation | Complete lifecycle and resources, then qualify Cloud Run, Compute Engine and GKE. |
| ingestion | 377,973 KJV rows matched. Altered verse and schema refused. | Complete types and rebuild all admitted inputs offline. |
| language1 | Independent component checks | Complete the remaining type, effect, I/O and reference gates and qualify together. |
| operational1 | Doctor, seed checks and production refusal | Finish host work, signed distribution, endurance and rollback qualification. |
| sdk | Go import tests and invalid signatures | Finish host work and per-platform distribution and library checks. |

Each cloud needs a designated test environment, spending limit and
authorization for creation and cleanup. No live cloud resources were
provisioned during this assessment.

## Level three

| Task | Entry evidence | Required before acceptance |
| --- | --- | --- |
| cloud1 | Three provider schemas passed | All three live deployments must pass the full lifecycle. |
| commonLibrary | [59 modules, 193 target programs and 668,021 Go comparisons](reference/README.md#library-execution-evidence) | Finish I/O and SDK work and qualify all [21 workloads](library.tsv) on applicable targets. |
| graph | Mention adapters, SQLite round trips and 2,048 admission decisions | Complete contracts, ingestion and geography. Rebuild and compare the persisted graph. |
| wire | Summary decoder, offline recovery and delayed assets | Complete contracts, stale-response, cache and scalar-offset checks. |

The library table records the compiler at `f0c1f63`. Subsequent changes to
worker effect declarations, conditional function selection and local plan
application have independent regression suites. Consult the recorded
compiler digest before using those measurements for another revision.

## Reproduce

Run from a full checkout with a rebuilt compiler and an authorized Atlas
checkout for the private checks. The Atlas changes are on
`lane/codex/WAVELET` at `458e91ea5`, compared with `4a292bae7`. Its ledger
records 37 implemented, 84 partial and 1,645 pending source paths. Admission
tests used disposable inputs. They did not serve HTTP or query a live graph.

```sh
python3 -B tests/levels.py
python3 -B tools/levels.py 0d9ba35 --depth 3 --require-complete
python3 -B tools/frontier.py --release
```

The last two commands deliberately exit nonzero until their criteria hold.
To repeat the underlying probes in Bash, include blocked nodes. Programs
requiring optional dependencies list their toolchains in the linked guides.

```bash
keys=()
while IFS=$'\t' read -r level key status waiting; do
    case "$level" in 1|2|3) keys+=("$key") ;; esac
done < <(python3 -B tools/levels.py 0d9ba35 --depth 3)
test "${#keys[@]}" = 34 &&
    python3 -B tools/frontier.py --start "${keys[@]}" --wvl "$WVL" --atlas "$ATLAS"
```
