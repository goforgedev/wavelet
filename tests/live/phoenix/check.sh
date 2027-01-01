#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
root=$PWD
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled" WVL_STDLIB="$PWD/stdlib"
export MIX_REBAR3="${MIX_REBAR3:-$(command -v rebar3)}"
d=tests/live/phoenix
cp "$d"/{mix.exs,mix.lock,server.exs,browser.cjs,service.cjs} "$work/"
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
# Stage an independently compiled revision with equivalent facet bounds.
mkdir "$work/next"
sed 's/axis < 3/axis <= 2/' examples/live/alternative.rs.wvl >"$work/revised.rs.wvl"
"$wvl" build --target live --entry Alternative.eligible \
    examples/live/fit.rs.wvl "$work/revised.rs.wvl" -o "$work/next/alternative"
node tools/targets/verify-live.mjs "$work/next/alternative" "$work/next/alternative/manifest.json"
cp "$bundle/alternative.erl" "$work/"
cp "$bundle"/public/* "$work/public/"
"$wvl" build --target beam-lib --entry Inventory.available \
    examples/live/inventory.rs.wvl -o "$work/inventory.erl"
"$wvl" web Fastener --checked examples/live/fit.rs.wvl -o "$work/public/fit.js"
"$wvl" web LiveChannel --checked stdlib/live/channel.rs.wvl -o "$work/public/channel.js"
"$wvl" web LiveSession --checked stdlib/live/{channel,session}.rs.wvl \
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
erlc -Werror -o next next/alternative/alternative.erl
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
function deploy(dir, prefix, expected) {
  const files = fs.readdirSync(dir).sort();
  if (files.some(name => name.startsWith("inventory."))) throw Error("private entry was published");
  const manifest = files.map(f => [f, crypto.createHash("sha256")
    .update(fs.readFileSync(dir + "/" + f)).digest("hex")]);
  if (new Map(manifest).get("alternative.wasm") !== expected) throw Error("staged digest");
  const id = crypto.createHash("sha256").update(JSON.stringify(manifest)).digest("hex");
  fs.renameSync(dir, "public/" + id);
  fs.writeFileSync(prefix + "version", id);
  fs.writeFileSync(prefix + "expected", expected);
  return id;
}
fs.renameSync("public", "assets");
fs.mkdirSync("public");
fs.cpSync("assets","updated",{recursive:true});
fs.cpSync("next/alternative/public","updated",{recursive:true});
const second = JSON.parse(fs.readFileSync("next/alternative/manifest.json")).files
  .find(f => f.file === wasm.file);
if (second.sha256 === wasm.sha256) throw Error("revised code did not change");
deploy("assets","",wasm.sha256);
deploy("updated","next/",second.sha256);
JS
node browser.cjs
