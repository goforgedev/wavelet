#!/usr/bin/env bash
# Use unmodified public consumers against the complete pool implementation.
set -euo pipefail
compiler=$(command -v "${1:?pass the compiler executable}")
shift
if (( $# == 0 )); then
    set -- js ts go beam jvm clr wasm arm64-macos x86_64-linux
fi
cd "$(dirname "$0")/../../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled"
base=tests/resources/portable
pool=stdlib/resources/pool.rs.wvl
dispatch_api=(stdlib/resources/pool_protocol.rs.wvl)
source "$base/public-worker.sh"
source "$base/real-tasks.sh"
source "$base/real-owners.sh"
source "$base/real-queue.sh"
source "$base/real-delivery.sh"
source "$base/real-exhaust.sh"
for target in "$@"; do
    echo "Testing $target pool ownership"
    test "$(public_worker_call ManualReference.main "$base/manual.rs.wvl")" = 102
    test "$(public_worker_call PoolSmoke.main "$base/../pool/main.rs.wvl")" = 42
    test "$(public_worker_call Incarnation.main "$pair_main")" = 42
    test "$("$compiler" run --target "$target" --entry Incarnation.main \
        "$work/same-id.rs.wvl" "$pool" "$pair_main")" = 0
    echo "$target first, duplicate, stale and foreign receipts passed"
    task_consumer_probes
    queue_consumer_probes
    expiry_probes
    delivery_probes
done
