#!/usr/bin/env bash
# The project gate provides a generated LawModel and the real LawNumbers.
set -euo pipefail
wvl=${1:?pass wvl}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/in"
model=$tmp/in/model.rs.wvl
provider=$tmp/in/numbers.rs.wvl
cp "${2:?pass generated consumer}" "$model"
cp "${3:?pass provider}" "$provider"
alias=List_Pair_6_UInt16_UInt64
entry=LawModel.lawSlice_take$alias
reject() {
    if "$@" > "$tmp/log" 2>&1; then
        echo "Unexpected proof success: $*" >&2
        exit 1
    fi
    test -s "$tmp/log"
    if grep -q 'kernel-checked' "$tmp/log"; then cat "$tmp/log"; exit 1; fi
}
verify() {
    "$wvl" verify --entry "$entry" --vector "$alias" "$model" --provider "$provider" "$@"
}
for op in lawAppend_ lawCopy_ lawSlice_take lawSlice_drop; do
    name=LawModel.$op$alias
    "$wvl" verify --entry "$name" --vector "$alias" "$model" --provider "$provider" |
        grep -F "$name — kernel-checked"
done
for view in rs py ml ex lisp law logo; do
    "$wvl" convert "$tmp/in" --to "$view" -o "$tmp/$view" > "$tmp/log"
    verify --against "$tmp/$view/model.$view.wvl" --against-provider "$tmp/$view/numbers.$view.wvl" |
        grep -Fq 'kernel-checked and replayed'
done
# Explicitly reuse the source provider with a different consumer view.
verify --against "$tmp/py/model.py.wvl" | grep -Fq 'kernel-checked and replayed'
# The same polymorphic copy checks on either side of a field rename.
# Neither the consumer nor provider layout may change under a receipt.
sed 's/^    digits: Text/    spelling: Text/;s/Exact_digits/Exact_spelling/g' "$provider" > "$tmp/changed.rs.wvl"
sed 's/^    first: Int,/    key: Int,/;s/Pair_6_UInt16_UInt64_first/Pair_6_UInt16_UInt64_key/g' "$model" > "$tmp/field.rs.wvl"
"$wvl" verify --entry "$entry" --vector "$alias" "$model" --provider "$tmp/changed.rs.wvl"
"$wvl" verify --entry "$entry" --vector "$alias" "$tmp/field.rs.wvl" --provider "$provider"
reject verify --against "$model" --against-provider "$tmp/changed.rs.wvl"
grep -Fq 'kernel replay rejected' "$tmp/log"
reject verify --against "$tmp/field.rs.wvl"
grep -Fq 'kernel replay rejected' "$tmp/log"
# Ordinary type checking still applies to the entire provider. An
# unrelated function is outside the theorem but must be well typed.
cp "$provider" "$tmp/bad.rs.wvl"
printf '\nfn unrelated() -> Int { false }\n' >> "$tmp/bad.rs.wvl"
reject verify --against "$model" --against-provider "$tmp/bad.rs.wvl"
grep -Fq 'bad.rs.wvl' "$tmp/log"
reject "$wvl" verify --entry "$entry" --vector "$alias" "$model"
reject "$wvl" verify --entry "$entry" "$model" --provider "$provider"
reject "$wvl" verify --entry "$entry" --vector Other "$model" --provider "$provider"
reject "$wvl" verify --entry "$entry" --vector "$alias" "$model" --against "$model" --against-provider "$provider"
reject verify --against-provider "$provider"
reject verify --provider "$provider"
cmp "$model" "$2"
cmp "$provider" "$3"
echo 'Checked four imported vector proofs in the complete model, seven views, provider reuse and stale or ill-typed layouts'
