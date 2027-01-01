#!/usr/bin/env bash
# Exercise real Wasm decisions from a Wavelet browser application.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
d=tests/browser/wasm
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB=$PWD/stdlib WVL_REFERENCE=$tmp/disabled
if [[ -z ${WVL_ESBUILD:-} ]]; then
    npm install --prefix "$tmp" --no-audit --no-fund --ignore-scripts esbuild@0.28.2
    export WVL_ESBUILD=$tmp/node_modules/.bin/esbuild
fi
export TMPDIR=$tmp
"$wvl" format --check "$d"
"$wvl" build --target live --entry Fastener.fits examples/live/fit.rs.wvl -o "$tmp/preview"
"$wvl" build --target wasm-lib --entry Symbols.choose \
    tests/targets/wasm_library/scalar.rs.wvl -o "$tmp/mark.wasm"
filter=$tmp/preview/public/preview.wasm
display=(page CatalogDisplay "$d"/*.rs.wvl --dependency "catalog-filter=$filter")
args=(--dependency "catalog-mark=$tmp/mark.wasm")
for n in 1 2; do
    "$wvl" "${display[@]}" "${args[@]}" --source-map -o "$tmp/catalog$n.html"
done
cmp "$tmp/catalog1.html" "$tmp/catalog2.html"
node - "$tmp/catalog1.html" <<'JS'
const assert = require('node:assert/strict')
const html = require('node:fs').readFileSync(process.argv[2], 'utf8')
const es = Buffer.from(html.match(/base64,([a-zA-Z0-9+/=]+)/)[1], 'base64').toString()
const map = JSON.parse(Buffer.from(es.split('base64,').at(-1), 'base64'))
assert(!es.includes('wavelet-wasm-'))
assert(!JSON.stringify(map).includes('wavelet-wasm-'))
for (const id of ['catalog-mark', 'catalog-filter', 'scalar'])
  assert(map.sources.includes('wavelet-wasm/' + id + '.mjs'))
assert(es.includes('WebAssembly.Module'))
JS
"$wvl" test-page "$tmp/catalog1.html" --offline --expect '✓ 1 match'
"$wvl" test-page "$tmp/catalog1.html" --offline --click 35,18 --expect '🚫 0 matches'
"$wvl" page DeviceProbe "$d"/gpu/probe.rs.wvl "$d"/fit.rs.wvl \
    --dependency "catalog-filter=$filter" -o "$tmp/gpu.html"
"$wvl" test-page "$tmp/gpu.html" --offline --expect 'Both Wasm decisions reached WebGL'

# Preserve the export name, change the result type. No artifact should
# survive this, a wrong module, a missing export or a duplicate binding.
cat > "$tmp/wrong.rs.wvl" <<'WVL'
module Symbols
export choose
fn choose(x: Bool, a: Char, b: Char) -> Bool { x }
WVL
"$wvl" build --target wasm-lib --entry Symbols.choose "$tmp/wrong.rs.wvl" -o "$tmp/wrong.wasm"
reject() {
    local reason=$1
    shift
    if "$wvl" "${display[@]}" "$@" -o "$tmp/invalid.html" >"$tmp/err" 2>&1; then exit 1; fi
    grep -F "$reason" "$tmp/err"
    test ! -e "$tmp/invalid.html"
}
reject 'Wasm declaration mismatch' --dependency "catalog-mark=$tmp/wrong.wasm"
reject 'Wasm declaration mismatch' --dependency "catalog-mark=$filter"
reject 'expected unique' "${args[@]}" "${args[@]}"
printf '\0asm\1\0\0\0' > "$tmp/empty.wasm"
reject 'expected one import-free' --dependency "catalog-mark=$tmp/empty.wasm"
test -z "$(find "$tmp" -name 'wavelet-wasm-*' -print)"
echo 'Wasm page, clicks, canvas, WebGL, deterministic maps and package checks passed'
