#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
bytes=stdlib/encoding/byte_view.rs.wvl
json=stdlib/encoding/json_stream.rs.wvl
zip=stdlib/encoding/archive.rs.wvl

# Build the ordinary callers directly against the checked library.
# No extracted definitions or additional clauses on the positive path.
test "$("$wvl" exec EncodingCalls.main "$bytes" "$json" "$zip" \
    tests/verify/encoding.rs.wvl)" = 42
"$wvl" compile ClassifierCheck.main stdlib/compiler/{bytes,tokens}.rs.wvl \
    compiler/parser/*.rs.wvl compiler/kernel/{term,reduce,infer,replay,boolean}.rs.wvl \
    tests/verify/classifiers_receipt.rs.wvl -o "$tmp/receipt.cjs"
check() {
    local got
    got=$({ printf %s "$1"; cat "$2"; } | node --stack-size=4000 "$tmp/receipt.cjs")
    test "$got" = "$3" || { echo "Unexpected result $got for $2" >&2; exit 1; }
}
check U "$bytes" 42
check J "$json" 42
check Z "$zip" 42

# Only negative controls get scratch files. Check the diagnostic,
# the absence of an artifact and the independent kernel verdict.
reject() {
    local tag=$1 owner=$2 key=$3 src=$4 change=$5 counterexample=$6
    shift 6
    sed "/^fn $key(/,/^}/$change" "$src" > "$tmp/changed.rs.wvl"
    if "$wvl" web "$owner" "$@" "$tmp/changed.rs.wvl" -o "$tmp/bad.mjs" \
        > "$tmp/log" 2>&1; then
        echo "accepted $owner.$key mutation" >&2; exit 1
    fi
    test ! -e "$tmp/bad.mjs"
    grep -Fq "proof failed for $counterexample" "$tmp/log" || { cat "$tmp/log"; exit 1; }
    check "$tag" "$tmp/changed.rs.wvl" 1
    sed "/^fn $key(/,/^}/ {
        /^    proves\$/,/^    }\$/d
    }" "$src" > "$tmp/stripped.rs.wvl"
    check "$tag" "$tmp/stripped.rs.wvl" 1
}
reject U ByteView continuation "$bytes" 's/b < 192/b <= 192/' b=192
reject J JsonStream digit "$json" 's/b <= 57/b <= 58/' b=58 "$bytes"
reject Z Archive safe "$zip" 's/c == 95 || c == 45/c == 94 || c == 45/' c=94 "$bytes"
echo '768 public byte cases and kernel table entries passed with six negative controls'
