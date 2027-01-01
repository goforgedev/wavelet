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
"$wvl" format --check stdlib/database/page.rs.wvl "$d"/*.rs.wvl \
    examples/service/{catalog,negotiated}.rs.wvl
"$wvl" run stdlib/node/host.rs.wvl >"$host"
node "$d/fixture.mjs" "$work/items.db"

src=(stdlib/node/sql_host.rs.wvl stdlib/text/{search,replace,parts,list,order,strconv}.rs.wvl
     stdlib/encoding/{byte_view,json_stream,json_write,json_marshal}.rs.wvl
     stdlib/database/{scan,page}.rs.wvl)
rows=stdlib/node/rows.rs.wvl
catalog=("${src[@]}" "$rows" stdlib/net/problem.rs.wvl
         stdlib/node/http_host.rs.wvl examples/service/catalog.rs.wvl)
"$wvl" web CatalogService "${catalog[@]}" -o "$work/catalog.mjs"
go run "$d/check.go" "$host" "$work/catalog.mjs" "$work/items.db"
"$wvl" web NegotiatedCatalog "${catalog[@]}" stdlib/net/media.rs.wvl \
    examples/service/negotiated.rs.wvl -o "$work/negotiated.mjs"
test "$(node "$host" "$work/negotiated.mjs" --db "catalog=$work/items.db" \
    --request GET '/items?group=missing')" = '[]'
cp "$d/accept/late.mjs" "$work/late.mjs"
test "$(node "$host" "$work/late.mjs" --request GET '/read')" = '"missing"'
if [[ ${WVL_LIBRARY_HTTP:-0} == 1 ]]; then
    go build -o "$work/accept" "$d/accept/check.go"
    "$work/accept" "$host" "$work"
    cp "$host" "$work/host.mjs"
    sed 's/active.varyAccept = true/active.varyAccept = false/' "$work/host.mjs" >"$host"
    if "$work/accept" "$host" "$work" >"$work/failed" 2>&1; then
        echo 'A missing Vary header survived' >&2
        exit 1
    fi
    grep -Fq 'unexpected Vary' "$work/failed"
    sed 's/active = undefined/void 0/' "$work/host.mjs" >"$host"
    if "$work/accept" "$host" "$work" >"$work/failed" 2>&1; then
        echo 'Late access to a request header survived' >&2
        exit 1
    fi
    grep -Fq "deferred Accept leaked" "$work/failed"
    cp "$work/host.mjs" "$host"
    echo 'Missing Vary and late Accept access both detected'
fi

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
