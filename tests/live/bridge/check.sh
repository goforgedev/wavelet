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
"$wvl" build --target live --entry ReplyLink.word "$src" -o "$tmp/word_policy"
cp "$tmp/word_policy/word_policy.erl" "$tmp/"
cp "$tmp/word_policy/public/word_policy.wasm" "$tmp/word.wasm"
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
# Terminate the external process after admission and before its reply.
sed '/const op = BigInt(data\[0\])/a\
  if (op === 2n) process.exit(17)
' adapter.mjs >crash.mjs
mv crash.mjs adapter.mjs
erl -noshell -pa . -eval 'ok=bridge_test:crash(),halt().'
echo 'OTP and Node passed typed delivery, suspension, replay, owner loss and reconnect'
