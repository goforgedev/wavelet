#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled" WVL_STDLIB="$PWD/stdlib"
base=tests/resources/packed
source=stdlib/browser/owned_packed.rs.wvl
"$wvl" format --check "$source" "$base"
page() {
    WVL_STDLIB="$1" "$wvl" page PackedScope "$base/page.rs.wvl" -o "$work/$2.html"
    "$wvl" test-page "$work/$2.html" --offline --expect "Packed ownership $3."
}
page "$WVL_STDLIB" correct passed
cp -R stdlib "$work/lib"
copy="$work/lib/browser/owned_packed.rs.wvl"
# Keep returning success from each terminal while omitting the host close.
# The page must observe a live stale handle before mount disposal.
mutant() {
    sed "$2" "$source" >"$copy"
    ! cmp -s "$source" "$copy" || exit 1
    page "$work/lib" "$1" failed
}
mutant cancel 's/discard(invoke(w, OpenWriter()))/capacity(invoke(w, OpenWriter())) >= 0/'
mutant decline 's/let cancelled = discard(target);/let cancelled = true;/'
mutant discard 's/release(invoke(b, OpenBuffer()))/valid(invoke(b, OpenBuffer()))/'
mutant finish 's/release(source) \&\& ok/ok \&\& release(source)/'

reject() {
    cat >"$work/bad.rs.wvl" <<WVL
module RejectPacked
import OwnedPacked (
    WriterOwner, BufferOwner, WriteView, ReadView, writeSize, bufferSize,
    putInt, cancelWriter, sealWriter, discardBuffer, finishBuffer
)
export main
$2
fn main()->Bool {true}
WVL
    if "$wvl" page RejectPacked "$work/bad.rs.wvl" -o "$work/bad.html" \
        >"$work/log" 2>&1; then
        echo "accepted $2" >&2
        exit 1
    fi
    grep -Fq "$1" "$work/log" || { cat "$work/log"; exit 1; }
    test ! -e "$work/bad.html"
}
reject 'duplicate linear use' 'fn draw(v:WriteView)->Bool needs {State} {putInt(v,0,2)}
fn bad(w:WriterOwner)->Bool needs {State} {
    let done=sealWriter(w,draw,discardBuffer);
    cancelWriter(w)
}'
reject 'duplicate linear use' 'fn see(v:ReadView)->Bool needs {State} {bufferSize(v)>0}
fn bad(b:BufferOwner)->Bool needs {State} {
    let done=finishBuffer(b,see);
    discardBuffer(b)
}'
reject 'unconsumed linear values' 'fn bad(w:WriterOwner)->Bool {true}'
reject 'unconsumed linear values' 'fn bad(b:BufferOwner)->Bool {true}'
reject 'branches consume different linear values' \
    'fn bad(b:BufferOwner,n:Bool)->Bool needs {State} {
        if n {discardBuffer(b)} else {false}
    }'
reject 'undeclared effects' 'fn bad(w:WriterOwner)->Bool {cancelWriter(w)}'
reject 'unknown value' 'fn bad(w:WriterOwner)->Bool {invoke(w,OpenWriter())}'
reject 'unknown value' 'fn bad(b:BufferOwner)->Bool {invoke(b,OpenBuffer())}'
reject 'borrowed, mutable or linear field' 'struct Saved { x: BufferOwner }'
reject 'invalid or cyclic signature bad' 'fn bad(v:WriteView)->WriteView {v}'
reject 'escaping borrow or mutable capture' 'type Later = fn(Int) -> Int
fn remembered(v:ReadView,i:Int)->Int {bufferSize(v)+i}
fn bad(v:ReadView)->Later {bind(remembered,v)}'
reject ': expected' 'fn bad(w:WriterOwner)->Bool needs {State} {discardBuffer(w)}'
echo 'Four cleanup mutations and twelve packed ownership rejections passed.'
