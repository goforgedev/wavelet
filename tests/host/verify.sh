#!/usr/bin/env bash
# A typed source check, proof issuance and independent replay must all pass.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl;; esac
cd "$(dirname "$0")/../.."
export WVL_STDLIB=$PWD/stdlib
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp tests/verify/{flag,other_index}.rs.wvl "$tmp/"
pairs=(
  ByteView.continuation:byte_view
  ByteView.appendByte:byte_view
  ByteView.appendPayload:byte_view
  JsonStream.digit:json_stream
  JsonStream.hex:json_stream
  JsonStream.appendHex:json_stream
  JsonStream.pairCode:json_stream
  Archive.safe:archive
)
for pair in "${pairs[@]}"; do
    "$wvl" verify --entry "${pair%:*}" "stdlib/encoding/${pair#*:}.rs.wvl" |
        grep -F "${pair%:*} — kernel-checked"
done
cd "$tmp"
export WVL_REFERENCE=$PWD/legacy
printf '#!/bin/sh\ntouch delegated\nexit 0\n' > legacy
chmod +x legacy
verify() {
    "$wvl" verify --entry "$@"
}
reject() {
    if "$@" >log 2>&1; then echo "unexpected success: $*" >&2; exit 1; fi
    test -s log
    if grep -q 'kernel-checked' log; then cat log; exit 1; fi
}
"$wvl" --help | grep -F 'wvl verify --entry'
"$wvl" verify --help | grep -F -- '--against'
for lang in rs py ml ex logo law lisp; do
    "$wvl" convert flag.rs.wvl --to "$lang" -o "bool-$lang"
    "$wvl" convert other_index.rs.wvl --to "$lang" -o "vector-$lang"
    verify CheckedFlag.pick flag.rs.wvl --against "bool-$lang/flag.$lang.wvl" |
        grep -F 'kernel-checked and replayed'
    verify ReadOther.after --vector Items "vector-$lang/other_index.$lang.wvl" \
        --against other_index.rs.wvl | grep -F 'kernel-checked and replayed'
done
reject verify CheckedFlag.main flag.rs.wvl
reject verify CheckedFlag.pick --vector Items flag.rs.wvl
reject verify ReadOther.after --vector Other other_index.rs.wvl
reject verify Wrong.pick flag.rs.wvl
reject verify CheckedFlag.missing flag.rs.wvl
reject verify CheckedFlag.pick flag.rs.wvl --against unknown.rs.wvl
reject verify CheckedFlag.pick flag.rs.wvl --vector
reject verify CheckedFlag.pick flag.rs.wvl --entry CheckedFlag.pick
reject verify CheckedFlag.pick .
reject "$wvl" verify flag.rs.wvl
# Both proofs are independently valid. A changed theorem must not accept
# a receipt from the original, even with a matching module and name.
sed 's/left \&\& !right/right \&\& !left/g;s/right || !left/left || !right/' \
    flag.rs.wvl > changed.rs.wvl
verify CheckedFlag.pick changed.rs.wvl
reject verify CheckedFlag.pick flag.rs.wvl --against changed.rs.wvl
grep -F 'kernel replay rejected' log
sed 's/!denied/denied/' flag.rs.wvl > false.rs.wvl
reject verify CheckedFlag.pick false.rs.wvl
grep -F 'proof failed' log
# Kernel evidence for pick cannot bypass ordinary checks on its module.
sed 's/42$/true/' flag.rs.wvl > wrong.rs.wvl
reject verify CheckedFlag.pick wrong.rs.wvl
cat >noexec.rs.wvl <<'WVL'
module Static
export hold
fn hold(x:Bool)->Bool proves {result == x} {x}
fn danger()->Int requires {false} {0}
fn main()->Int {danger()}
WVL
verify Static.hold noexec.rs.wvl
"$wvl" format --check noexec.rs.wvl
test ! -e delegated
echo 'Independent replay across seven views and altered theorem checks passed'
