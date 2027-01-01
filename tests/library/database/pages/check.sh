#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$work/disabled"
export GOWORK=off GOPROXY=off GOTOOLCHAIN=local
d=tests/library/database/pages
mkdir -p "$work/node_modules/wavelet-node"
host="$work/node_modules/wavelet-node/host.mjs"
"$wvl" format --check stdlib/database/page.rs.wvl "$d"/*.rs.wvl
"$wvl" run stdlib/node/host.rs.wvl >"$host"
node "$d/fixture.mjs" "$work/items.db"

src=(stdlib/node/sql_host.rs.wvl stdlib/text/{search,replace,parts,list,order,strconv}.rs.wvl
     stdlib/encoding/{byte_view,json_stream,json_write,json_marshal}.rs.wvl
     stdlib/database/{scan,page}.rs.wvl)
rows=stdlib/node/rows.rs.wvl
"$wvl" web CatalogService "${src[@]}" "$rows" stdlib/net/problem.rs.wvl \
    stdlib/node/http_host.rs.wvl "$d/catalog.rs.wvl" -o "$work/catalog.mjs"
go run "$d/check.go" "$host" "$work/catalog.mjs" "$work/items.db"

# An open result table counts against a 64-result cap until its owner
# releases it. Repeat 320 accesses and check a 256-row boundary in the same request.
pressure() {
    "$wvl" web PagePressure "${src[@]}" "$1" "$d/pressure.rs.wvl" -o "$work/$2.mjs"
    test "$(node "$host" "$work/$2.mjs" --request GET /)" = "$3"
}
pressure "$rows" pressure true
sed 's/releaseRows(Ticket_handle(consume(owner)))/Ticket_handle(consume(owner)) > 0/' \
    "$rows" >"$work/leak.rs.wvl"
pressure "$work/leak.rs.wvl" leak false
echo '320 scoped SQLite accesses and a 256-row page passed, release omission detected'
