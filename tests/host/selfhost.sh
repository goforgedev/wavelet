#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:?pass a rebuilt compiler}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl;; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB=$PWD/stdlib WVL_REFERENCE=$tmp/absent
reject() {
    if "$wvl" "$@" > "$tmp/error" 2>&1; then
        echo "unexpected success $*"; exit 1
    fi
}
cp -R examples/constrained "$tmp/input"
"$wvl" typecheck --entry Shop.main "$tmp/input"
sed 's/redeem(a) +/redeem(a) + redeem(a) +/' "$tmp/input/main.rs.wvl" > "$tmp/bad.rs.wvl"
reject typecheck "$tmp/input/choices.rs.wvl" "$tmp/bad.rs.wvl"
grep -q 'duplicate linear use' "$tmp/error"
reject typecheck --compare "$tmp/input"
reject selfhost --archive "$tmp/input"
grep -q 'already exists' "$tmp/error"
reject selfhost --self-check --archive "$tmp/unused"
reject selfhost --stages 4 --archive "$tmp/unused"
test ! -e "$tmp/unused"
"$wvl" selfhost --archive "$tmp/output" --stages 2 > "$tmp/report"
cd "$tmp/output"
cmp report.json ../report
cmp stage1.cjs stage2.cjs
node <<'JS'
const fs = require('node:fs')
const assert = require('node:assert/strict')
const report = JSON.parse(fs.readFileSync('report.json','utf8'))
function digest(file){
  return require('node:crypto').createHash('sha256')
      .update(fs.readFileSync(file)).digest('hex')
}
for(const [file, hash] of Object.entries(report.files))assert.equal(digest(file),hash)
assert.equal(report.outputs.length,2)
assert.equal(report.repeated,true)
for(const stage of report.outputs){
  assert.equal(stage.digest,digest(stage.file))
  assert.equal(+stage.answer,parseInt(report.seed.slice(0,6),16)*2+1)
}
JS
bin=$(command -v node)
PATH='' HOME="$tmp" WVL_STDLIB="$PWD/stdlib" "$bin" --stack-size=4000 stage2.cjs \
    typecheck --entry Challenge.main challenge.rs.wvl
echo 'Self-hosted two isolated stages with identical bytes and fresh arithmetic'
