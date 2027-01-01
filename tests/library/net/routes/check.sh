#!/usr/bin/env bash
set -euo pipefail
wvl=$1
work=$2/router-live
d=tests/library/net
mkdir -p "$work/node_modules/wavelet-node"
sources=(stdlib/text/{search,replace,parts,list,order}.rs.wvl \
    stdlib/encoding/escaped.rs.wvl stdlib/path/slash.rs.wvl stdlib/net/{query,local_route}.rs.wvl "$d/links.rs.wvl")
host=$work/node_modules/wavelet-node/host.mjs
"$wvl" format --check "$d"/{links,query_host,query_page}.rs.wvl
"$wvl" run stdlib/node/host.rs.wvl >"$host"
"$wvl" web QueryHost "${sources[@]}" stdlib/net/routes.rs.wvl \
    stdlib/encoding/{byte_view,json_stream,json_write,json_marshal}.rs.wvl \
    stdlib/node/http_host.rs.wvl "$d/query_host.rs.wvl" -o "$work/service.mjs"
go run "$d/routes/check.go" "$host" "$work/service.mjs" "$work/replies.ndjson"
"$wvl" page QueryHistory "${sources[@]}" "$d/query_page.rs.wvl" -o "$work/history.html"
"$wvl" format --check stdlib/net/route_history.rs.wvl "$d/local_page.rs.wvl"
"$wvl" page LocalPage "${sources[@]}" stdlib/net/route_history.rs.wvl \
    "$d/local_page.rs.wvl" -o "$work/local.html"
if [[ ${WVL_LIBRARY_BROWSER:-0} == 1 ]]; then
    "$wvl" test-page "$work/local.html" --offline --expect 'Local route passed'
    "$wvl" test-page "$work/history.html" --offline --expect 'Query history passed'
fi
