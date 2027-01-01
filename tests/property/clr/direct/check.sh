#!/usr/bin/env bash
set -euo pipefail
compiler=$(command -v "${1:-wvl}")
case "$compiler" in /*) ;; *) compiler="$PWD/$compiler";; esac
d=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp "$d"/{identity.lawspec,Counter.cs} "$work"
cp "$d/../../threshold.lawspec" "$work"
cd "$work"
unset WVL_COUNT WVL_CASE WVL_REPLAY WVL_SEED WVL_LAW
export WVL_REFERENCE="$work/disabled"
export DOTNET_NOLOGO=1 DOTNET_CLI_TELEMETRY_OPTOUT=1
runtime=$(command -v dotnet)

"$compiler" spec hegel identity.lawspec --target clr --bindings Counter.cs \
    -o suite --seed 42 --count 64
test -s suite/laws.json
test -x suite/test.sh
test ! -e suite/check.mjs
test ! -e suite/model.mjs
cmp Counter.cs suite/Counter.cs
grep -q 'global::Counter.@copy(' suite/WaveletMain.cs
grep -q 'global::Counter.@echo(' suite/WaveletMain.cs
if grep -Eq 'hegelLink|Process.Start|WVL_CHECK' suite/*.cs; then exit 1; fi
bash suite/test.sh > passed
test "$(grep -c 'passed=' passed)" = 6
grep 'lawCase1 passed=64 seed=42' passed
grep 'lawCase3 passed=1' passed
grep 'lawCase6 passed=64' passed

# Change only the binding. The compiled checker must work without any CLI.
cd suite
dll=bin/Release/net10.0/HegelTest.dll
expect() {
    local status=0
    PATH=/nonexistent WVL_CHECK=/missing "$runtime" "$dll" >output 2>&1 || status=$?
    if [[ "$status" != "$1" ]] || ! grep -Fq "$2" output; then
        cat output >&2
        exit 1
    fi
}
sed 's/=> x;/=> x >= 7 ? 0 : x;/' ../Counter.cs >Counter.cs
dotnet build -c Release --no-restore
export WVL_LAW=lawCase1
expect 1 'lawCase1 falsified WVL_CASE=7'
grep -Fx 'lawCase1 falsified WVL_CASE=7' output
blob=$(sed -n 's/^reproduction blob: //p' output)
test -n "$blob"
unset WVL_LAW
WVL_REPLAY="$blob" expect 3 'Select WVL_LAW'
WVL_CASE=7 expect 3 'Select WVL_LAW'
WVL_LAW=unknown expect 3 'Unknown WVL_LAW'
WVL_LAW=lawCase2 WVL_CASE=7 expect 3 'WVL_CASE requires one Int32'
WVL_LAW=lawCase3 WVL_REPLAY="$blob" expect 3 'Cannot replay a fixed case'
export WVL_LAW=lawCase1
WVL_REPLAY= expect 3 'Empty WVL_REPLAY'
WVL_COUNT=0 expect 3 'WVL_COUNT must be positive'
WVL_REPLAY="$blob" WVL_SEED=92 expect 1 'lawCase1 falsified WVL_CASE=7'
WVL_CASE=6 expect 0 'passed=1'
WVL_CASE=7 expect 1 'lawCase1 falsified WVL_CASE=7'
WVL_CASE=7 WVL_REPLAY="$blob" expect 3 'Choose WVL_CASE or WVL_REPLAY'
sed 's/=> x;/=> throw new System.Exception("failed call");/' ../Counter.cs >Counter.cs
dotnet build -c Release --no-restore
expect 3 'infrastructure error: failed call'
unset WVL_LAW
cd ..

"$compiler" spec hegel threshold.lawspec --target clr -o standalone
test -s standalone/WaveletMain.cs
if "$compiler" spec hegel identity.lawspec --target clr -o missing >log 2>&1; then
    exit 1
fi
grep -F 'provide --bindings Class.cs' log
test ! -e missing
echo 'Direct CLR bindings, shrinking, replay and failure checks passed'
