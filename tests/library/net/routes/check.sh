#!/usr/bin/env bash
set -euo pipefail
wvl=$1
work=$2/router-live
d=tests/library/net
mkdir -p "$work/node_modules/wavelet-node"
sources=(stdlib/text/{search,replace,parts,list,order}.rs.wvl \
    stdlib/encoding/escaped.rs.wvl stdlib/path/slash.rs.wvl stdlib/net/{query,local_route}.rs.wvl "$d/links.rs.wvl")
host=$work/node_modules/wavelet-node/host.mjs
"$wvl" format --check "$d"/{links,query_host,problem_host,query_page}.rs.wvl
"$wvl" run stdlib/node/host.rs.wvl >"$host"
service=("${sources[@]}" stdlib/net/{routes,problem}.rs.wvl \
    stdlib/encoding/{byte_view,json_stream,json_write,json_marshal}.rs.wvl \
    stdlib/node/http_host.rs.wvl "$d/query_host.rs.wvl")
"$wvl" web QueryHost "${service[@]}" -o "$work/service.mjs"
"$wvl" web ProblemHost "${service[@]}" "$d/problem_host.rs.wvl" -o "$work/typed.mjs"
go run "$d/routes/check.go" "$host" "$work/service.mjs" "$work/replies.ndjson"
go run "$d/routes/check.go" "$host" "$work/typed.mjs" "$work/typed.ndjson" problem
"$wvl" page QueryHistory "${sources[@]}" "$d/query_page.rs.wvl" -o "$work/history.html"
"$wvl" format --check stdlib/net/route_history.rs.wvl "$d/local_page.rs.wvl"
"$wvl" page LocalPage "${sources[@]}" stdlib/net/route_history.rs.wvl \
    "$d/local_page.rs.wvl" -o "$work/local.html"
if [[ ${WVL_LIBRARY_BROWSER:-0} == 1 ]]; then
    "$wvl" test-page "$work/local.html" --offline --expect 'Local route passed'
    "$wvl" test-page "$work/history.html" --offline --expect 'Query history passed'
fi
