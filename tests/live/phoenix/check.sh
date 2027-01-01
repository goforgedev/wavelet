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
    examples/live/fit.rs.wvl -o "$work/fit.erl"
bundle=$work/alternative
"$wvl" build --target live --entry Alternative.eligible \
    examples/live/{fit,alternative}.rs.wvl -o "$bundle"
node tools/targets/verify-live.mjs "$bundle" "$bundle/manifest.json"
# Keep the trusted digest with the service. Compile the same ABI with
# different semantics outside the public tree to exercise deployment drift.
cp "$bundle/manifest.json" "$work/paired.json"
sed 's/axis < 3/axis < 1/' examples/live/alternative.rs.wvl >"$work/wrong.rs.wvl"
"$wvl" build --target wasm-lib --entry Alternative.eligible \
    examples/live/fit.rs.wvl "$work/wrong.rs.wvl" -o "$work/wrong.wasm"
cp "$bundle/alternative.erl" "$work/"
cp "$bundle"/public/* "$work/public/"
"$wvl" build --target beam-lib --entry Inventory.available \
    examples/live/inventory.rs.wvl -o "$work/inventory.erl"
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
erlc -Werror fit.erl alternative.erl inventory.erl
erl -noshell -pa . -eval '
  0 = inventory:call(0, 1),
  0 = inventory:call(3, -1),
  7 = inventory:call(10, 3),
  false = alternative:call(3, 6, 0, 0, 0, 6, 1, 12),
  halt().'
# Address the ordered set of public modules by content. Relative imports
# stay in the same deployment directory during reconnects and updates.
node - <<'JS'
const fs = require("node:fs");
const crypto = require("node:crypto");
const pair = JSON.parse(fs.readFileSync("paired.json"))
const wasm = pair.files.find(f => f.file === "public/alternative.wasm")
const bytes = fs.readFileSync(wasm.file)
const wrong = fs.readFileSync("wrong.wasm")
function shape(bytes) {
  const module = new WebAssembly.Module(bytes)
  const [data] = WebAssembly.Module.customSections(module, "wavelet.scalar.1")
  return Buffer.from(data)
}
if (bytes.equals(wrong) || !shape(bytes).equals(shape(wrong))) {
  throw Error("expected a distinct module with the same scalar ABI")
}
fs.writeFileSync("expected",wasm.sha256)
const files = fs.readdirSync("public").sort();
if (files.some(name => name.startsWith("inventory."))) throw Error("private entry was published");
const manifest = files.map(f => [f, crypto.createHash("sha256")
  .update(fs.readFileSync("public/" + f)).digest("hex")]);
const id = crypto.createHash("sha256").update(JSON.stringify(manifest)).digest("hex");
fs.renameSync("public", "assets");
fs.mkdirSync("public");
fs.renameSync("assets", "public/" + id);
fs.writeFileSync("version", id);
JS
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
