#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$work/disabled"
export GOWORK=off GOPROXY=off GOTOOLCHAIN=local
d=tests/library/math/pcg
"$wvl" format --check "$d/task.rs.wvl"
"$wvl" run stdlib/node/workers.rs.wvl >"$work/workers.mjs"
"$wvl" web DeliveryGate stdlib/resources/delivery_gate.rs.wvl -o "$work/gate.mjs"
"$wvl" web WorkerGrants stdlib/resources/worker_grants.rs.wvl -o "$work/grants.mjs"
"$wvl" web ResourcePool stdlib/resources/pool_protocol.rs.wvl \
    stdlib/resources/pool.rs.wvl -o "$work/pool.mjs"
"$wvl" exec NodeWorkers.workerEntry stdlib/node/workers.rs.wvl >"$work/task-entry.mjs"
inputs=(stdlib/math/{words,wide,pcg}.rs.wvl stdlib/text/strconv.rs.wvl)
"$wvl" web PartitionTask "${inputs[@]}" "$d/task.rs.wvl" -o "$work/task.mjs"
go run "$d/reference.go" > "$work/expected"
node "$d/check.mjs" "$work"
# A one-word overlap between consecutive partitions must change the result.
sed 's/part \* 8/part * 7/' "$d/task.rs.wvl" >"$work/overlap.rs.wvl"
"$wvl" web PartitionTask "${inputs[@]}" "$work/overlap.rs.wvl" -o "$work/overlap.mjs"
mv "$work/overlap.mjs" "$work/task.mjs"
if node "$d/check.mjs" "$work" >"$work/failure" 2>&1; then
    echo 'Overlapping partitions went undetected' >&2
    exit 1
fi
grep -Fq 'worker partition mismatch' "$work/failure"
echo 'Overlapping worker streams detected'
"$wvl" format --check "$d/resume.rs.wvl"
mkdir "$work/resume"
cp "$work/task-entry.mjs" "$work/resume/"
binary=(stdlib/encoding/{byte_view,fixed}.rs.wvl stdlib/math/{words,wide,pcg,pcg_binary}.rs.wvl)
"$wvl" web ResumePartition "${binary[@]}" "$d/resume.rs.wvl" -o "$work/resume/task.mjs"
go build -o "$work/reference" "$d/frames/main.go"
"$work/reference" emit >"$work/frames"
node "$d/frames.mjs" "$work"
"$work/reference" verify <"$work/replies"
# Retain the draws but exchange the state words before resuming with Go.
sed 's/appendBinary(buffer_freeze(out), h, l)/appendBinary(buffer_freeze(out), l, h)/' \
    "$d/resume.rs.wvl" >"$work/invert.rs.wvl"
"$wvl" web ResumePartition "${binary[@]}" "$work/invert.rs.wvl" -o "$work/invert.mjs"
mv "$work/invert.mjs" "$work/resume/task.mjs"
node "$d/frames.mjs" "$work" --reversed-words
if "$work/reference" verify <"$work/replies" >"$work/failure" 2>&1; then
    echo 'Reversed checkpoint words went undetected' >&2
    exit 1
fi
grep -Fq 'worker checkpoint mismatch at 0' "$work/failure"
echo 'Go rejected swapped worker checkpoint words'
