#!/usr/bin/env bash
# Called by the library suite after the browser and package fixtures exist.
set -euo pipefail
wvl=$1
work=$2
d=tests/library/net
sources=(stdlib/encoding/byte_view.rs.wvl stdlib/net/content_type.rs.wvl)
"$wvl" format --check stdlib/net/grant_content.rs.wvl "$d/header.rs.wvl"
if "$wvl" run --target js --entry ContentProbe.invalid "${sources[@]}" \
        "$d/content_type.rs.wvl" >"$work/failed" 2>&1; then
    echo 'Invalid byte window was accepted' >&2
    exit 1
fi
grep -q 'requires failed' "$work/failed" || { cat "$work/failed" >&2; exit 1; }
sources+=(stdlib/net/grant_content.rs.wvl stdlib/io/{read,grant_read}.rs.wvl stdlib/text/strconv.rs.wvl)
probe=("$wvl" build --target js --entry CheckHeader.main "${sources[@]}")
"${probe[@]}" "$d/header.rs.wvl" -o "$work/header.cjs"
sed '/let s = inspect(r, claim);/i\
    let stopped = close_reader(r);
' "$d/header.rs.wvl" >"$work/inactive.rs.wvl"
if "${probe[@]}" "$work/inactive.rs.wvl" -o "$work/inactive.cjs" >"$work/failed" 2>&1; then
    echo 'Closed grant was accepted' >&2
    exit 1
fi
grep -q 'use of closed or revoked' "$work/failed" || { cat "$work/failed" >&2; exit 1; }
[[ ! -e "$work/inactive.cjs" ]]
mkdir "$work/headers"
(
    cd "$work/headers"
    printf 'image/png' >label
    echo '{"version":1,"readers":{"claim":"label"},"writers":{"out":"prefix"}}' >denied.json
    if node ../header.cjs --grants denied.json --audit-grants >result 2>audit; then exit 1; fi
    grep -q 'permission denied for readers grant source' audit
    grep -q '"active":0' audit
    [[ ! -e prefix ]]
)
fixtures=("$work/bytes.html" tools/npm/lawspec/package.json)
for path in "$work/bits.wasm" "$work/page.png" \
    "${WVL_LIBRARY_LAND:-}" "${WVL_LIBRARY_LAWSPEC_TGZ:-}"; do
    if [[ -s "$path" ]]; then fixtures+=("$path"); fi
done
go run "$d/check.go" "$work/headers" "$work/header.cjs" "${fixtures[@]}"
