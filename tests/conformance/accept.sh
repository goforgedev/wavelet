#!/usr/bin/env bash
# This gate is deliberately strict. Unavailable targets are failures.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled" WVL_STDLIB="$PWD/stdlib"
"$wvl" format --check .
"$wvl" spec fmt --check compiler/lawspec tests/lawspec/project \
    tests/lawspec/units tests/conformance
"$wvl" spec generate compiler/lawspec/rules.lawspec --target wavelet \
    --module LawRules -o "$work/rules.rs.wvl"
cmp stdlib/lawspec/structured/rules.rs.wvl "$work/rules.rs.wvl"
for project in compiler/lawspec .; do
    "$wvl" project "$project" --list > "$work/targets"
    test -s "$work/targets"
    while IFS=$'\t' read -r name kind entry; do
        echo "Checking $project $name"
        "$wvl" project "$project" "$name" </dev/null
    done < "$work/targets"
done
WVL="$wvl" bash tests/lawspec/formatting/check.sh
bash tests/lawspec/dialects/unit.sh "$wvl"
python3 tests/lawspec/dialects/check.py "$wvl"
bash tests/property/native.sh "$wvl"
for suite in format/cli verify/check verify/kernel browser/exports/check views/check views/projects convert/check lawspec/views/check \
    lawspec/refined/check lawspec/examples/check \
    conformance/automatic conformance/check; do
    bash "tests/$suite.sh" "$wvl"
done
bash tests/resources/check.sh "$wvl"
WVL="$wvl" bash tests/resources/aliases/check.sh
bash tests/resources/identity/check.sh "$wvl"
bash tests/resources/callees/check.sh "$wvl"
bash tests/resources/callbacks/check.sh "$wvl"
bash tests/resources/returns/check.sh "$wvl"
bash tests/resources/exits/check.sh "$wvl"
bash tests/resources/contention/check.sh "$wvl"
bash tests/resources/transactions/check.sh "$wvl"
bash tests/resources/inventory/check.sh "$wvl"
bash tests/resources/pool/check.sh "$wvl"
bash tests/resources/queue/check.sh "$wvl"
bash tests/resources/race/check.sh "$wvl"
bash tests/resources/tasks/check.sh "$wvl"
bash tests/resources/failure/check.sh "$wvl"
bash tests/resources/deadlines/check.sh "$wvl"
bash tests/resources/restart/check.sh "$wvl"
bash tests/resources/outbox/check.sh "$wvl"
bash tests/resources/restart/proof.sh "$wvl"
bash tests/verify/vector.sh "$wvl"
bash tests/verify/vector_kernel.sh "$wvl"
bash tests/verify/vector_values.sh "$wvl"
bash tests/verify/vector_audit.sh "$wvl"
bash tests/verify/proof_targets.sh "$wvl"
bash tests/verify/kernel_views.sh "$wvl"
bash tests/verify/vector_distinct.sh "$wvl"
bash tests/verify/index_bounds.sh "$wvl"
bash tests/verify/index_read.sh "$wvl"
bash tests/verify/conditional.sh "$wvl"
bash tests/verify/append.sh "$wvl"
bash tests/verify/projection.sh "$wvl"
bash tests/verify/clamp.sh "$wvl"
bash tests/verify/imported/check.sh "$wvl"
bash tests/verify/octets.sh "$wvl"
bash tests/verify/classifiers.sh "$wvl"
bash tests/verify/scan.sh "$wvl"
bash tests/host/bootstrap.sh "$wvl"
bash tests/host/doctor.sh "$wvl"
bash tests/host/inspect.sh "$wvl"
bash tests/host/verify.sh "$wvl"
bash tests/host/reference.sh "$wvl"
bash tests/targets/arguments.sh "$wvl"
bash tests/targets/signed.sh "$wvl"
bash tests/targets/scalars.sh "$wvl"
bash tests/targets/go/check.sh "$wvl"
bash tests/browser/checked/check.sh "$wvl"
bash tests/targets/stack.sh "$wvl"
bash tests/targets/beam_library/check.sh "$wvl"
bash tests/targets/wasm_library/check.sh "$wvl"
bash tests/targets/live/check.sh "$wvl"
bash tests/browser/wasm/check.sh "$wvl"
bash tests/live/check.sh "$wvl"
bash tests/live/actor/check.sh "$wvl"
bash tests/live/worker/check.sh "$wvl"
bash tests/live/bridge/check.sh "$wvl"
bash tests/live/phoenix/check.sh "$wvl"
bash tests/node/check.sh "$wvl"
bash tests/library/check.sh "$wvl"
bash tests/resources/portable/check.sh "$wvl"
bash tests/property/check.sh "$wvl"
bash tests/conformance/targets.sh "$wvl"
echo "All conformance checks passed"
