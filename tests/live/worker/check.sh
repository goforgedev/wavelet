#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled" WVL_STDLIB="$PWD/stdlib"
d=tests/live/worker
src=(stdlib/pi/{endpoint_host,endpoint}.rs.wvl)
"$wvl" format --check "${src[@]}" "$d"
mkdir -p "$work/node_modules/wavelet-node"
cp "$d/endpoint.mjs" "$work/node_modules/wavelet-node/"
cp "$d"/{run,worker}.mjs "$work/"
"$wvl" web ReplyWorker "${src[@]}" "$d/service.rs.wvl" -o "$work/service.mjs"
node "$work/run.mjs"
reject() {
    cat >"$work/bad.rs.wvl" <<WVL
module Reuse
import ReplyEndpoint (Endpoint,forward,respond,abandon,handle)
export bad
$2
WVL
    if "$wvl" web Reuse "${src[@]}" "$work/bad.rs.wvl" -o "$work/bad.mjs" \
        >"$work/log" 2>&1; then
        echo "accepted $2" >&2
        exit 1
    fi
    grep -F "$1" "$work/log" || { cat "$work/log"; exit 1; }
    test ! -e "$work/bad.mjs"
}
reject 'duplicate linear use' 'fn bad(t:Endpoint)->Bool needs {State} {
    let sent = respond(t,1);
    respond(t,2)
}'
reject 'duplicate linear use' 'fn bad(t:Endpoint)->Bool needs {State} {
    let moved = forward(t);
    abandon(t)
}'
reject 'unconsumed linear values' 'fn bad(t:Endpoint)->Bool {true}'
reject 'branches consume different linear values' \
    'fn bad(t:Endpoint,n:Bool)->Bool needs {State} {
        if n {forward(t)} else {false}
    }'
reject 'borrowed, mutable or linear field' 'struct Saved { x: Endpoint }
fn bad()->Bool {true}'
reject 'unknown value' 'fn bad(t:Endpoint)->Text {invoke(t,OpenGrant())}'
reject 'undeclared effects' 'fn bad(t:Endpoint)->Bool {respond(t,1)}'
echo "Endpoint ownership rejections passed"
