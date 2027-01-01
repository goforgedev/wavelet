#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl;; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_REFERENCE=$tmp/not-present
files=(examples/kernel/append.json examples/kernel/involution.json)
run() { "$wvl" kernelcheck "$@"; }
reject() {
    if run "$@" >"$tmp/out" 2>"$tmp/err"; then
        echo "Unexpected success: $*"; exit 1
    fi
    test ! -s "$tmp/out"
    test -s "$tmp/err"
}
run "${files[@]}" --replay tests/host/kernel/archive.json >"$tmp/report"
run --infer "${files[@]}" >"$tmp/claims"
run --normalize "${files[@]}" >"$tmp/forms"
reject --replay "$tmp/report" "${files[1]}" "${files[0]}"
reject --replay "$tmp/report" "${files[0]}"
reject --infer --normalize "${files[0]}"
reject --replay "$tmp/claims" "${files[@]}"
sed s/kernel-checked/assumed/ "$tmp/report" >"$tmp/other"
reject --replay "$tmp/other" "${files[@]}"
run --emit-js "$tmp/proofs.cjs"
reject --emit-js "$tmp/proofs.cjs"
node tests/host/kernel/compare.cjs "$tmp" "${files[@]}"
cd "$tmp"
printf '%s' '{"term":["true"],"type":["Bool"]}' >positive
run positive >saved
printf '%s' '{"term":["false"],"type":["Bool"]}' >positive
run positive >/dev/null
reject --replay saved positive
for bad in \
    '{"term":["refl",["Bool"],["true"]],"type":["Eq",["Bool"],["true"],["false"]]}' \
    '{"term":["true"],"type":["Nat"]}' \
    '{"term":["var",0],"type":["Bool"]}' \
    '{"term":["U",0],"type":["U",0]}' \
    '{"term":["U",0.0],"type":["U",1]}' \
    '{"term":["true"],"type":["Bool"],"trusted":true}' \
    '{"term":["false"],"t\\u0065rm":["true"],"type":["Bool"]}'; do
    printf '%s' "$bad" >wrong
    reject --infer positive wrong
    reject --normalize wrong
done
echo "Kernel checks, replay, inference, normalization and standalone jobs passed"
