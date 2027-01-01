#!/usr/bin/env bash
# Check the exact nested expression in the real decoder under a shared
# guard. Its dependencies retain their own declarations and contracts.
set -euo pipefail
cd "$(dirname "$0")/../.."
src=compiler/interfaces/literals.rs.wvl
awk -f tests/verify/ascii.awk "$src" |
    sed 's/^export asciiEnd$/export asciiEnd, escapeWindow, paddedOctets, prepared/'
awk -v strict=1 -f tests/verify/window.awk "$src"
awk -f tests/verify/padded.awk "$src"
echo 'fn prepared(src: Bytes, i: Int) -> Text'
awk -v strict=1 -f tests/verify/window.awk "$src" |
    sed -n '/^    requires/,/^    proves/ { /^    proves/d; p; }'
echo '    proves { 2 <= text_len(result) }'
sed -n '/^fn escaped(/,/^}/ {
    s/^    let text = \(paddedOctets(.*)\);$/{ \1 }/p
}' "$src"
