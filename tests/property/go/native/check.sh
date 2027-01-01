#!/usr/bin/env bash
set -euo pipefail
compiler=$(command -v "$1")
case "$compiler" in /*) ;; *) compiler="$PWD/$compiler";; esac
d=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp "$d/../../java/native/identity.lawspec" "$d/identity.go" "$work"
cp "$d/../../threshold.lawspec" "$work"
cd "$work"
unset WVL_COUNT WVL_CASE WVL_REPLAY WVL_SEED WVL_LAW
export WVL_REFERENCE="$work/disabled" GOWORK=off
"$compiler" spec hegel identity.lawspec --target go --bindings identity.go \
    -o suite --seed 42 --count 64
test -s suite/laws.json
test -x suite/test.sh
test ! -e suite/model.mjs
test ! -e suite/check.mjs
cmp identity.go suite/identity.go
grep -q 'return copy(' suite/wavelet_model.go
grep -q 'return echo(' suite/wavelet_model.go
if grep -Eq 'hegelLink|os/exec' suite/*.go; then exit 1; fi
bash suite/test.sh > passed
test "$(grep -c -- '--- PASS: TestWavelet/lawCase' passed)" = 4
grep -E 'lawCase1 passed=64 seed=42' passed
cd suite
# Observe the real draws and change only the implementation under test.
sed 's/return x }/println("observed", x); if x >= 7 { return 0 }; return x }/' \
    ../identity.go >identity.go
go test -mod=readonly -c -o check .
refute() {
    if PATH=/nonexistent WVL_CHECK=/missing ./check -test.v >output 2>&1; then
        cat output >&2
        exit 1
    fi
    grep -Fq "$1" output || { cat output >&2; exit 1; }
}
export WVL_LAW=lawCase1
refute 'falsified lawCase1 WVL_REPLAY=[7]'
awk '$1=="observed" && $2>7 { larger=1 } END { exit !larger }' output
WVL_SEED=78 WVL_REPLAY='[7]' refute 'falsified lawCase1 WVL_REPLAY=[7]'
test "$(grep '^observed ' output)" = 'observed 7'
WVL_CASE=7 refute 'falsified lawCase1 WVL_REPLAY=[7]'
WVL_REPLAY='[2147483648]' refute 'invalid Int32'
WVL_REPLAY='[6]' refute 'failure did not reproduce'
WVL_LAW=lawCase2 WVL_REPLAY='[1]' refute 'JSON array'
WVL_LAW=missing refute 'no matching law'
sed 's/return x }/panic("intentional") }/' ../identity.go >identity.go
go test -mod=readonly -c -o check .
refute 'infrastructure error: intentional'
if grep -q 'falsified' output; then exit 1; fi
cd ..
"$compiler" spec hegel threshold.lawspec --target go -o standalone
test -s standalone/wavelet_model.go
if "$compiler" spec hegel identity.lawspec --target go -o bad >logs 2>&1; then
    echo 'Unexpectedly accepted missing Go binding' >&2
    exit 1
fi
test ! -e bad
grep -E 'bindings' logs
echo 'Direct Go Hegel properties, shrinking, typed replay and failures passed'
