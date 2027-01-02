#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
base=tests/resources/files
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled" WVL_STDLIB="$PWD/stdlib"
"$wvl" format --check "$base" stdlib/browser/files*.rs.wvl
"$wvl" page FileChecks "$base/files.rs.wvl" -o "$work/files.html"

# Do not permit a wrong declaration even when the import is unreachable.
for member in 'filePng(Text, Text, Int) -> Int' \
              'fileChoose(Text, Int) -> Text' \
              'fileContents(Text) -> Text' 'fileOther() -> Int'; do
    printf 'foreign BadFile "wavelet:files"\n{\n    fn %s\n}\n' "$member" \
        > "$work/bad.rs.wvl"
    if "$wvl" page FileChecks "$base/files.rs.wvl" "$work/bad.rs.wvl" \
        -o "$work/rejected.html" >"$work/out" 2>&1; then
        echo "Accepted invalid file binding $member" >&2
        exit 1
    fi
    grep -Fq 'invalid wavelet:files binding' "$work/out" || {
        cat "$work/out" >&2
        exit 1
    }
    test ! -e "$work/rejected.html"
done

# DOM clients that do not use files do not carry a picker or a URL registry.
"$wvl" page PageLifecycle tests/resources/page/lifecycle.rs.wvl \
    -o "$work/control.html"
node - "$work" <<'NODE'
const { readFileSync } = require('node:fs')
const assert = require('node:assert/strict')
for (const label of ['files', 'control']) {
  const html = readFileSync(process.argv[2] + '/' + label + '.html', 'utf8')
  const src = html.match(/data:text\/javascript;base64,([^"]+)/)[1]
  const body = Buffer.from(src, 'base64').toString()
  assert.equal(body.includes('function fileChoose('), label === 'files')
}
NODE
node "$base/browser.cjs" "$work/files.html"
