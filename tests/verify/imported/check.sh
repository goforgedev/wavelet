#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
project="$tmp/project"
here="$PWD/tests/verify/imported"
mkdir -p "$project/lib" "$project/proof"
cp compiler/parser/*.rs.wvl compiler/kernel/{term,reduce,infer,replay,vector}.rs.wvl \
    stdlib/compiler/bytes.rs.wvl "$project/lib/"
cp "$here/manifest.rs.wvl" "$project/wavelet.rs.wvl"
cp "$here/consumer.rs.wvl" stdlib/lawspec/numbers.rs.wvl "$project/proof/"
cp tests/lawspec/units/collections.lawspec "$tmp/"
"$wvl" spec generate "$tmp/collections.lawspec" --target wavelet -o "$tmp/full.rs.wvl"
# Preserve the generated declarations, changing only the module
# boundary to expose the private helpers to this typed consumer.
kind=Pair_6_UInt16_UInt64
{
    echo 'module LawModel'
    echo 'import LawNumbers (Exact)'
    echo "export $kind,List_$kind,lawAppend_List_$kind,lawSlice_takeList_$kind,lawSlice_dropList_$kind"
    grep "^type List_$kind = " "$tmp/full.rs.wvl"
    sed -n "/^struct $kind$/,/^}/p" "$tmp/full.rs.wvl"
    for name in lawAppend_List lawCopy_List lawSlice_takeList lawSlice_dropList; do
        sed -n "/^fn ${name}_$kind(/,/^}/p" "$tmp/full.rs.wvl"
    done
} > "$tmp/generated.rs.wvl"
"$wvl" format "$tmp/generated.rs.wvl"
test "$(grep -c '^    proves$' "$tmp/generated.rs.wvl")" = 4
# The CLI receives the whole generated module, with no source edits.
bash "$here/cli.sh" "$wvl" "$tmp/full.rs.wvl" "$project/proof/numbers.rs.wvl"
# The project transport ignores stdin. Generate Wavelet literals before
# each run, compare restored bytes, then let the project compiler read
# the very same files. Never rely on a checked-in snapshot.
embed() {
    local name
    "$wvl" format "$project/proof/model.rs.wvl" "$project/proof/numbers.rs.wvl"
    {
        echo 'module ProofSources'
        echo 'export model, numbers'
        for name in model numbers; do
            echo "fn $name() -> Text {"
            "$wvl" exec EmbedSource.main stdlib/compiler/bytes.rs.wvl \
                stdlib/encoding/json_write.rs.wvl "$here/embed.rs.wvl" \
                < "$project/proof/$name.rs.wvl"
            echo '}'
        done
    } > "$project/proof/sources.rs.wvl"
    "$wvl" format "$project/proof/sources.rs.wvl"
    for name in model numbers; do
        "$wvl" exec "ProofSources.$name" "$project/proof/sources.rs.wvl" > "$tmp/restored"
        cp "$project/proof/$name.rs.wvl" "$tmp/$name.input"
        { cat "$tmp/$name.input"; printf '\n'; } | cmp - "$tmp/restored"
    done
}

unchanged() {
    cmp "$tmp/model.input" "$project/proof/model.rs.wvl"
    cmp "$tmp/numbers.input" "$project/proof/numbers.rs.wvl"
}

reject() {
    embed
    if "$wvl" project "$project" verify >"$tmp/log" 2>&1; then
        echo "Unexpected success for $1" >&2
        exit 1
    fi
    unchanged
    grep -Fq "$1" "$tmp/log" || { cat "$tmp/log"; exit 1; }
}

cp "$tmp/generated.rs.wvl" "$project/proof/model.rs.wvl"
embed
"$wvl" project "$project" verify
unchanged
# These models still typecheck and return the right typed pairs.
# A missing proof must nevertheless turn the project target red.
for op in take drop; do
    sed "/^fn lawSlice_${op}List_/,/^}/ {
        /^    proves$/,/^    }$/d
    }" "$tmp/generated.rs.wvl" > "$project/proof/model.rs.wvl"
    test "$(grep -c '^    proves$' "$project/proof/model.rs.wvl")" = 3
    reject "$op proof rejected"
    grep -Fq 'expected all four pair proofs checked' "$tmp/log"
done
# A false copy cannot reach the consumer at all.
sed '/^fn lawCopy_/,/^}/s/i + 1/i + 2/' "$tmp/generated.rs.wvl" > "$project/proof/model.rs.wvl"
reject 'unsupported proof fragment'
echo 'Typed pair project checked the live copies and rejected three mutations'
