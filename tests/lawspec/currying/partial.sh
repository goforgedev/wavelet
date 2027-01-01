#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl;; esac
cd "$(dirname "$0")/../../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB=$PWD/stdlib WVL_REFERENCE=$tmp/disabled
cp tests/lawspec/currying/partial.lawspec "$tmp/"
cd "$tmp"
args=(--engine standalone --count 128)
"$wvl" spec test partial.lawspec "${args[@]}" >log
grep -F '3 laws, 3 quantified' log
grep -F 'passed' log
# The disabled branch returns x. It cannot commute.
sed 's/commutative| (extremum true true)/commutative| (extremum true false)/' \
    partial.lawspec >bad.lawspec
if "$wvl" spec test bad.lawspec "${args[@]}" >log 2>&1; then exit 1; fi
grep -F 'failed law minimum' log
# Two different closures over the same named operation must stay distinct.
sed 's/choose false 2/choose true 2/' partial.lawspec >bad.lawspec
if "$wvl" spec test bad.lawspec "${args[@]}" >log 2>&1; then exit 1; fi
grep -F 'failed law same inputs' log
bad() {
    sed "s/commutative| (extremum true true)/commutative| ($1)/" partial.lawspec >bad.lawspec
    if "$wvl" spec generate bad.lawspec --target wavelet -o out.rs.wvl >log 2>&1; then
        echo "unexpected acceptance $1" >&2; exit 1
    fi
    test ! -e out.rs.wvl
    grep -Fq 'expected a closed binary operation' log || { cat log >&2; exit 1; }
}
bad 'extremum true'
bad 'extremum false true 1'
bad 'extremum true x'
bad 'extremum 1 true'
bad 'choose false 0'
bad 'unknown true false'
echo 'Typed residual operations passed binary, unary, two mutants and six rejections'
