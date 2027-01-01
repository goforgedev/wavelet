#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
root=$PWD
work=$(mktemp -d)
pid=
cleanup() {
    if [[ -n "$pid" ]]; then
        kill "$pid" 2>/dev/null || true
        wait "$pid" || true
    fi
    rm -rf "$work"
}
trap cleanup EXIT
export WVL_REFERENCE="$work/disabled" WVL_STDLIB="$PWD/stdlib"
export MIX_REBAR3="${MIX_REBAR3:-$(command -v rebar3)}"
d=tests/live/phoenix
cp "$d"/{mix.exs,mix.lock,server.exs,browser.cjs} "$work/"
mkdir "$work/public"
cp "$d/client.js" "$work/public"
"$wvl" format --check examples/live stdlib/live
"$wvl" build --target beam-lib --entry Fastener.fits \
    examples/live/fit.rs.wvl -o "$work/wavelet_program.erl"
"$wvl" web Fastener examples/live/fit.rs.wvl -o "$work/public/fit.js"
"$wvl" web LiveChannel stdlib/live/channel.rs.wvl -o "$work/public/channel.js"
"$wvl" web LiveSession stdlib/live/{channel,session}.rs.wvl \
    -o "$work/public/session.js"
cd "$work"
npm install --ignore-scripts --no-audit --no-fund --prefix "$work" \
    playwright-core@1.62.1
mix deps.get --check-locked
cmp mix.lock "$root/$d/mix.lock"
mix deps.compile
mix format --check-formatted server.exs mix.exs
cp deps/phoenix/priv/static/phoenix.mjs public/phoenix.js
cp deps/phoenix_live_view/priv/static/phoenix_live_view.esm.js public/live.js
erlc wavelet_program.erl
elixir -pa . -S mix run server.exs >service.log 2>&1 &
pid=$!
for _ in {1..300}; do
    if [[ -s port ]]; then break; fi
    if ! kill -0 "$pid" 2>/dev/null; then break; fi
    sleep 0.1
done
if [[ ! -s port ]] || ! node browser.cjs "http://127.0.0.1:$(cat port)"; then
    tail -60 service.log >&2
    exit 1
fi
