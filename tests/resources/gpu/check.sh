#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled" WVL_STDLIB="$PWD/stdlib"
base=tests/resources/gpu
source=stdlib/browser/owned_gl.rs.wvl
"$wvl" format --check "$source" "$base"
page() {
    WVL_STDLIB="$1" "$wvl" page ScopedTriangle "$base/page.rs.wvl" \
        examples/browser/triangle.rs.wvl -o "$work/$2.html"
    "$wvl" test-page "$work/$2.html" --offline --expect "Scoped GPU $3."
}
page "$WVL_STDLIB" ok passed
node "$base/trap.mjs" "$work/ok.html"
"$wvl" test-page "$work/ok.html" --offline --expect "Shader trap cleaned up."
cp -R stdlib "$work/lib"
for mode in drop decline;do
    if [[ $mode == drop ]]; then
        pattern='s/dispose(invoke(owner, RedeemDevice()))/ready(invoke(owner, RedeemDevice()))/'
    else
        pattern='s/dispose(c) \&\& ok/ok \&\& dispose(c)/'
    fi
    sed "$pattern" "$source" >"$work/lib/browser/owned_gl.rs.wvl"
    ! cmp -s "$source" "$work/lib/browser/owned_gl.rs.wvl" || exit 1
    page "$work/lib" "$mode" failed
done
reject() {
    cat >"$work/bad.rs.wvl" <<WVL
module RejectGPU
import OwnedGL (Frame, DeviceOwner, cancelDevice, renderFrame, dimensions)
import WebGL2 (Context, Size)
export main
$2
fn main()->Bool {true}
WVL
    if "$wvl" page RejectGPU "$work/bad.rs.wvl" -o "$work/bad.html" \
        >"$work/log" 2>&1; then
        echo "accepted $2" >&2
        exit 1
    fi
    grep -Fq "$1" "$work/log" || { cat "$work/log"; exit 1; }
    test ! -e "$work/bad.html"
}
reject 'duplicate linear use' 'fn paint(v:Frame)->Bool needs {State} {true}
fn bad(d:DeviceOwner)->Bool needs {State} {
    let ok = renderFrame(d,paint);
    cancelDevice(d)
}'
reject 'unconsumed linear values' 'fn bad(d:DeviceOwner)->Bool {true}'
reject 'branches consume different linear values' \
    'fn bad(d:DeviceOwner,b:Bool)->Bool needs {State} {
        if b {cancelDevice(d)} else {false}
    }'
reject 'undeclared effects' 'fn bad(d:DeviceOwner)->Bool {cancelDevice(d)}'
reject 'undeclared effects' 'fn bad(v:Frame)->Size {dimensions(v)}'
reject 'unknown value' 'fn bad(d:DeviceOwner)->Context {invoke(d,RedeemDevice())}'
reject 'borrowed, mutable or linear field' 'struct Saved { x: DeviceOwner }'
reject 'invalid or cyclic signature bad' 'fn bad(v:Frame)->Frame {v}'
reject 'escaping borrow or mutable capture' 'type Later = fn(Int) -> Size needs State
fn remember(v:Frame,i:Int)->Size needs {State} {dimensions(v)}
fn bad(v:Frame)->Later {bind(remember,v)}'
echo 'Scoped GPU pixels, two release mutations and nine ownership refusals passed.'
