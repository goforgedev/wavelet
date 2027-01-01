#!/usr/bin/env bash
set -euo pipefail
wvl=$1
work=$2/routes
d=tests/library/net
mkdir -p "$work/node_modules/wavelet-node"
sources=(stdlib/text/{search,replace,parts,list,order}.rs.wvl \
    stdlib/encoding/escaped.rs.wvl stdlib/net/query.rs.wvl "$d/links.rs.wvl")
host=$work/node_modules/wavelet-node/host.mjs
"$wvl" format --check "$d"/{links,query_host,query_page}.rs.wvl
"$wvl" run stdlib/node/host.rs.wvl >"$host"
"$wvl" web QueryHost "${sources[@]}" stdlib/encoding/json_write.rs.wvl \
    stdlib/node/http_host.rs.wvl "$d/query_host.rs.wvl" -o "$work/service.mjs"
go run "$d/routes/check.go" "$host" "$work/service.mjs"
"$wvl" page QueryHistory "${sources[@]}" "$d/query_page.rs.wvl" -o "$work/history.html"
if [[ ${WVL_LIBRARY_BROWSER:-0} == 1 ]]; then
    "$wvl" test-page "$work/history.html" --offline --expect 'Query history passed'
fi
