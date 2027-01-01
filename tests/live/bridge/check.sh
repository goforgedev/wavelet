#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_REFERENCE="$tmp/disabled" WVL_STDLIB="$PWD/stdlib"
d=tests/live/bridge
src=stdlib/pi/link.rs.wvl
"$wvl" format --check "$d" "$src" stdlib/pi/deliver.rs.wvl
"$wvl" spec fmt --check "$d/link.lawspec"
law=("$wvl" spec test "$d/link.lawspec" --engine standalone --count 512
    --seed 7331 --bindings "$d/bindings.rs.wvl")
"${law[@]}" --bindings "$src"
mutate() {
    sed "$1" "$src" > "$tmp/changed.rs.wvl"
    if "${law[@]}" --bindings "$tmp/changed.rs.wvl" > "$tmp/log" 2>&1; then
        echo "accepted $1" >&2
        exit 1
    fi
    grep -F 'failed law' "$tmp/log"
}
mutate 's/if !authorized/if authorized/'
mutate 's/if !finished && !succeeded/if !finished/'
mutate 's/if finished && succeeded/if finished/'
mutate 's/expected == given/given == given/'
mutate 's/word(given, value)/true/'
mutate 's/tag == 1/tag == 4/'
mutate 's/tag == 0/tag >= 0/'
mutate 's/1114111/65535/'
mutate 's/epoch != incoming/epoch != epoch/'
mutate 's/!peer/false/'
mutate 's/serial > latest/serial >= latest/'
mutate 's/remaining > 0/remaining >= 0/g'
mutate 's/used == capacity/used > capacity/'
mutate 's/reserved <= latest/reserved == latest/'
mutate 's/used > 0/used >= 0/'
"$wvl" build --target live --entry ReplyLink.window "$src" -o "$tmp/link_policy"
cp "$tmp/link_policy/link_policy.erl" "$tmp/"
cp "$tmp/link_policy/public/link_policy.wasm" "$tmp/link.wasm"
cp "$tmp/link_policy/public/scalar.mjs" tools/targets/isolate.mjs "$tmp/"
"$wvl" build --target live --entry ReplyLink.typed "$src" -o "$tmp/typed_policy"
cp "$tmp/typed_policy/typed_policy.erl" "$tmp/"
cp "$tmp/typed_policy/public/typed_policy.wasm" "$tmp/typed.wasm"
"$wvl" build --target live --entry ReplyLink.poll "$src" -o "$tmp/poll_policy"
cp "$tmp/poll_policy/poll_policy.erl" "$tmp/"
cp "$tmp/poll_policy/public/poll_policy.wasm" "$tmp/poll.wasm"
"$wvl" build --target beam-lib --entry ReplyAuthority.decision \
    stdlib/pi/reply.rs.wvl -o "$tmp/wavelet_program.erl"
# The local deployer controls the allowlist. Only a digest travels on the pipe.
"$wvl" build --target live --entry Fastener.fits \
    examples/live/fit.rs.wvl -o "$tmp/fit"
"$wvl" build --target live --entry Symbols.choose \
    tests/targets/wasm_library/scalar.rs.wvl -o "$tmp/choice"
"$wvl" build --target live --entry Symbols.scale \
    tests/targets/wasm_library/scalar.rs.wvl -o "$tmp/scale"
for bundle in fit choice scale; do
    node tools/targets/verify-live.mjs "$tmp/$bundle" "$tmp/$bundle/manifest.json"
    cp "$tmp/$bundle/$bundle.erl" "$tmp/"
done
"$wvl" run stdlib/node/workers.rs.wvl > "$tmp/workers.mjs"
"$wvl" web WorkerGrants stdlib/resources/worker_grants.rs.wvl -o "$tmp/grants.mjs"
"$wvl" web DeliveryGate stdlib/resources/delivery_gate.rs.wvl -o "$tmp/gate.mjs"
"$wvl" web ResourcePool stdlib/resources/{pool_protocol,pool}.rs.wvl -o "$tmp/pool.mjs"
"$wvl" web ReplyDelivery stdlib/pi/{endpoint_host,endpoint,deliver}.rs.wvl \
    -o "$tmp/delivery.mjs"
mkdir -p "$tmp/node_modules/wavelet-node"
cp tests/live/worker/endpoint.mjs "$tmp/node_modules/wavelet-node/"
cp tests/live/actor/reply_port.erl "$d"/*.erl "$d/adapter.mjs" "$tmp/"
cd "$tmp"
erlc -Werror *.erl
erl -noshell -pa . -eval 'ok=bridge_test:run(),halt().'
# Flip a valid Bool to Int with the same bits. Then send a non-Boolean
# payload under the correct return tag. Both must close without delivery.
cp adapter.mjs original.mjs
for change in 's/result.message,job.tag/1n,0/' 's/result.message,job.tag/2n,1/'; do
    sed "$change" original.mjs > adapter.mjs
    ! cmp -s original.mjs adapter.mjs
    erl -noshell -pa . -eval 'ok=bridge_test:wrong_type(),halt().'
done
mv original.mjs adapter.mjs
# Hold the first successful computation until it is explicitly revoked.
# No wall-clock ordering assumptions are needed for this trace.
cp adapter.mjs normal.mjs
sed '/job.answer = compute/a\
  if (serial === 1n) job.answer = job.answer.then(v => new Promise(done => {\
    if (cancel.signal.aborted) done();\
    else cancel.signal.addEventListener("abort", () => done(), {once:true});\
  }))
' normal.mjs >adapter.mjs
grep -q 'serial === 1n' adapter.mjs
erl -noshell -pa . -eval 'ok=bridge_test:stalled(),halt().'
mv normal.mjs adapter.mjs
# Terminate the external process after admission and before its reply.
sed '/const op = BigInt(data\[0\])/a\
  if (op === 2n) process.exit(17)
' adapter.mjs >crash.mjs
mv crash.mjs adapter.mjs
erl -noshell -pa . -eval 'ok=bridge_test:crash(),halt().'
echo 'OTP and Node passed typed delivery, suspension, replay, owner loss and reconnect'
