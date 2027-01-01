#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled" WVL_STDLIB="$PWD/stdlib" MIX_ENV=prod
d=tests/live/otp
"$wvl" format --check "$d"
mkdir "$work"/{src,lib,next,bad}
cp "$d"/{mix.exs,peer.exs} "$work/"
cp "$d"/stock_service.erl "$work/src/"
cp "$d"/stock_check.ex "$work/lib/"
"$wvl" build --target beam-lib --entry Inventory.available \
    examples/live/inventory.rs.wvl -o "$work/src/stock.erl"
"$wvl" build --target beam-lib --entry Reserve.remaining \
    examples/live/inventory.rs.wvl "$d/reserve.rs.wvl" -o "$work/next/stock.erl"
sed 's/reserved), 1)/reserved), 2)/' "$d/reserve.rs.wvl" >"$work/mutant.rs.wvl"
"$wvl" build --target beam-lib --entry Reserve.remaining \
    examples/live/inventory.rs.wvl "$work/mutant.rs.wvl" -o "$work/bad/stock.erl"
cd "$work"
mix format --check-formatted mix.exs lib/stock_check.ex peer.exs
erlc -Werror -o bad bad/stock.erl
erlc -Werror -o next next/stock.erl
mix compile --warnings-as-errors
mix release --quiet
runner=_build/prod/rel/stock_check/bin/stock_check
check='StockCheck.run(System.fetch_env!("UPGRADE"))'
UPGRADE="$work/next/stock.beam" "$runner" eval "$check"
if UPGRADE="$work/bad/stock.beam" "$runner" eval "$check" >log 2>&1; then
    echo 'accepted incorrect stock reserve' >&2
    exit 1
fi
grep -F 'revised policy mismatch {2, 5}' log || { cat log; exit 1; }

# Isolate the two local nodes from any existing developer distribution.
export HOME="$work/home"
mkdir "$HOME"
ERL_EPMD_PORT=$(node -e '
const s=require("node:net").createServer()
s.listen(0,"127.0.0.1",()=>{ console.log(s.address().port); s.close() })')
export ERL_EPMD_PORT ERL_EPMD_ADDRESS=127.0.0.1
epmd -address 127.0.0.1 -port "$ERL_EPMD_PORT" &
epid=$!
trap 'kill "$epid" 2>/dev/null || true; wait "$epid" 2>/dev/null || true; rm -rf "$work"' EXIT
elixir --name stock_main@127.0.0.1 \
  --erl "+S 2 -start_epmd false -kernel inet_dist_use_interface {127,0,0,1}" \
  -pa "$work/_build/prod/lib/stock_check/ebin" peer.exs
