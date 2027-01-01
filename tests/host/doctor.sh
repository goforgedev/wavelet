#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl;; esac
cd "$(dirname "$0")/../.."
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
export WVL_REFERENCE=$d/absent
nodebin=$(command -v node)
version=$("$wvl" --version)
version=${version#Wavelet }
cd "$d"
mkdir -p node_modules/{.bin,@goforgedev/{wavelet,lawspec}} early empty
bin=$d/node_modules/.bin
wave=$d/node_modules/@goforgedev/wavelet
law=$d/node_modules/@goforgedev/lawspec
cp "$wvl" "$wave/wvl.cjs"
ln -s ../@goforgedev/wavelet/wvl.cjs "$bin/wvl"
ln -s ../@goforgedev/lawspec/lawspec.cjs "$bin/lawspec"
printf '{"name":"@goforgedev/wavelet","version":"%s","bin":{"wvl":"wvl.cjs"}}' "$version" > "$wave/package.json"
metadata() {
    printf '{"name":"%s","version":"%s","bin":{"lawspec":"lawspec.cjs"}}' "$1" "$2" > "$law/package.json"
}
metadata @goforgedev/lawspec "$version"
# All lookups are passive. A shadow executable cannot supply its own verdict.
printf '#!/bin/sh\n: > "%s"\n' "$d/called" > "$law/lawspec.cjs"
chmod +x "$law/lawspec.cjs"
cp "$law/lawspec.cjs" early/wvl
cp "$law/lawspec.cjs" early/lawspec
inspect() {
    PATH=$1 "$nodebin" --stack-size=4000 "$wave/wvl.cjs" doctor --json --check > report
}
reject() {
    if inspect "$1"; then exit 1; fi
    grep -q "$2" report
}
inspect "$bin:$d/early"
node - <<'JS'
const {commands,ok}=JSON.parse(require('node:fs').readFileSync('report'))
const assert=require('node:assert/strict')
assert.equal(ok,true)
assert.equal(commands.wvl.length,2)
assert.equal(commands.lawspec.length,2)
assert.equal(commands.wvl[0].real,commands.lawspec[0].compiler)
assert.equal(commands.lawspec[1].status,'other package')
JS
reject "$d/early:$bin" 'different compiler'
reject "$d/empty" '"wvl":\[\]'
metadata lawspec "$version"
reject "$bin" 'other package'
metadata @goforgedev/lawspec 0.1.0
reject "$bin" 'version mismatch'
metadata @goforgedev/lawspec "$version"
mkdir -p "$law/node_modules/@goforgedev/wavelet"
cp "$wave/wvl.cjs" "$law/node_modules/@goforgedev/wavelet/"
reject "$bin" 'different compiler'
test ! -e "$d/called"
echo 'Doctor passed PATH order, shadowing, missing and mismatched installations'
