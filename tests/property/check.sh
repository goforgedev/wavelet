#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
base=$(cd "$(dirname "$0")/../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
unset WVL_LAW WVL_REPLAY WVL_CASE WVL_SEED WVL_COUNT
export WVL_REFERENCE=$work/disabled
spec() {
    if [[ -n ${LAWSPEC:-} ]]; then
        "$LAWSPEC" "$@"
    else
        "$wvl" spec "$@"
    fi
}
# Copy inputs so a read-only checkout can run the suite.
cp -R "$base/tests/conformance" cases
cp -R "$base/tests/lawspec/project" project
cp "$base/tests/lawspec/invalid/empty_domain.lawspec" empty.lawspec
cp "$base/tests/property/threshold.lawspec" threshold.lawspec
cp "$base/tests/lawspec/views/forms.rs.wvl" forms.rs.wvl
spec hegel cases/portable.lawspec --bindings cases/bindings.rs.wvl \
  --seed 42 --count 512 -o passing
test -x passing/check.mjs
test -s passing/go/property_test.go
test -s passing/rust/src/main.rs
test -s passing/clr/Program.cs
test -s passing/java/LawCheck.java
test -s passing/python/runner.py
cp passing/package.json .
npm install --ignore-scripts --no-audit --no-fund
bash "$base/tests/property/sorting.sh" "$wvl"
bash "$base/tests/property/harness.sh" "$wvl"
bash "$base/tests/property/descriptions.sh" "$wvl" \
    "$base/examples/lawspec/views/canonical/parcels.lawspec"
bash "$base/tests/property/guards.sh" "$wvl" "$work"
node passing/test.mjs > report
test "$(grep -c '^Hegel passed' report)" = 9
spec hegel cases/library.lawspec --bindings cases/library.rs.wvl \
    --bindings "$base/stdlib/encoding/byte_view.rs.wvl" \
    --bindings "$base/stdlib/encoding/json_stream.rs.wvl" \
    --bindings "$base/stdlib/encoding/json_write.rs.wvl" --count 512 > report
test "$(grep -c '^Hegel passed' report)" = 7
cp -R "$base/tests/resources/pool" pool
spec hegel pool/pool.lawspec --bindings pool/bindings.rs.wvl \
    --bindings "$base/stdlib/resources/pool_protocol.rs.wvl" \
    --bindings "$base/stdlib/resources/pool.rs.wvl" --count 512 >report
test "$(grep -c '^Hegel passed' report)" = 5
cp -R "$base/tests/resources/queue" queue
spec hegel queue/queue.lawspec --bindings queue/bindings.rs.wvl \
    --bindings "$base/stdlib/resources/pool_protocol.rs.wvl" \
    --bindings "$base/stdlib/resources/pool.rs.wvl" --seed 42 --count 512 >report
test "$(grep -c '^Hegel passed' report)" = 10
echo 'Hegel passed all ten queue laws'
cp -R "$base/tests/resources/restart" restart
spec hegel restart/retention.lawspec --bindings restart/bindings.rs.wvl \
    --bindings "$base/stdlib/resources/receipts.rs.wvl" \
    --seed 42 --count 512 >report
test "$(grep -c '^Hegel passed' report)" = 10
test "$(grep -c '/ row ' report)" = 5
grep -F 'row 5: 65534, 3, 65535, true' report
echo 'Hegel passed five receipt laws and five table rows'
cp -R "$base/tests/resources/outbox" outbox
spec hegel outbox/outbox.lawspec --bindings outbox/bindings.rs.wvl \
    --bindings "$base/stdlib/resources/receipts.rs.wvl" \
    --bindings "$base/stdlib/resources/outbox.rs.wvl" \
    --seed 42 --count 512 >report
test "$(grep -c '^Hegel passed' report)" = 11
test "$(grep -c '/ row ' report)" = 7
echo 'Hegel passed four outbox laws and seven table rows'
cp -R "$base/tests/resources/tasks" tasks
spec hegel tasks/completion.lawspec --bindings tasks/bindings.rs.wvl \
    --bindings "$base/stdlib/resources/pool_protocol.rs.wvl" \
    --seed 42 --count 512 >report
test "$(grep -c '^Hegel passed' report)" = 7
echo 'Hegel passed all seven completion laws'
spec hegel project/application.lawspec --units project --count 64
spec test project/application.lawspec --units project --count 16 >preferred
grep 'Hegel passed' preferred
spec test project/application.lawspec --units project --engine standalone --count 16 >explicit
grep 'js seed=42 count=16 passed' explicit
spec test project/application.lawspec --units project --engine hegel --count 16 >explicit
grep 'Hegel passed' explicit
for d in rs ml py ex logo lisp law; do
    "$wvl" convert forms.rs.wvl --to "$d" -o "$d"
    spec hegel "$d/forms.$d.wvl" --seed 7331 --count 64 >report
    test "$(grep -c '^Hegel passed' report)" = 2
done
if spec hegel empty.lawspec >report 2>&1; then exit 1; fi
grep -q 'FilterTooMuch\|Unsatisfiable' report
spec hegel threshold.lawspec --count 100 -o broken
if node broken/test.mjs > report 2>&1; then exit 1; fi
grep -F 'const draw_1 = 7n' report
blob=$(sed -n 's/.*reproduceFailure("\([^"]*\)").*/\1/p' report)
test -n "$blob"
if WVL_LAW=lawCase1 WVL_REPLAY="$blob" node broken/test.mjs >report 2>&1; then
    exit 1
fi
grep -F 'const draw_1 = 7n' report
grep -F 'failed law lawCase1 Integers are smaller than seven' report
WVL_CASE=6 broken/check.mjs
status=0
WVL_CASE=7 broken/check.mjs || status=$?
test "$status" = 1
status=0
WVL_CASE=2147483648 broken/check.mjs 2>err || status=$?
test "$status" = 3
mv broken/model.mjs broken/hidden.mjs
status=0
WVL_CASE=7 broken/check.mjs 2>err || status=$?
test "$status" = 3
echo 'Hegel direct draws, discards, shrinking and replay passed'
