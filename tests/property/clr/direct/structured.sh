#!/usr/bin/env bash
# Real CLR implementation calls with no Node or compiler on the replay PATH.
set -euo pipefail
wvl=$(command -v "${1:?pass the compiler}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
d=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp "$d/../../direct/"{point,list,bounds}.lawspec "$tmp"
cp "$d/Adapter.cs" "$tmp"
export DOTNET_NOLOGO=1 DOTNET_CLI_TELEMETRY_OPTOUT=1
export WVL_REFERENCE=$tmp/disabled
runtime=$(command -v dotnet)
cd "$tmp"
unset WVL_LAW WVL_CASE WVL_REPLAY WVL_SEED WVL_COUNT
expect() {
    local status=0
    PATH=/absent "$runtime" bin/Release/net10.0/HegelTest.dll > log 2>&1 || status=$?
    if [[ $status != "$1" ]] || ! grep -Fq "$2" log; then
        cat log
        exit 1
    fi
}
for unit in list point bounds; do
    "$wvl" spec hegel "$unit.lawspec" --target clr --bindings Adapter.cs \
        --count 128 --seed 42 -o "$unit"
    (
        cd "$unit"
        test ! -e model.mjs
        test ! -e check.mjs
        cmp Bindings.cs ../Adapter.cs
        bash test.sh > build.log
        expect 0 'lawCase1 passed=128 seed=42'
        export WVL_LAW=lawCase1
        if [[ $unit == bounds ]]; then
            WVL_CASE='[-2147483648,0,1,2,2147483647]' expect 0 'passed=1'
        else
            WVL_CASE='[-2147483648,2147483647]' expect 0 'passed=1'
        fi
        for bad in null '[1.2,2]' '[-2147483649,0]' '["1",0]' '[[],0]'; do
            WVL_CASE=$bad expect 3 'infrastructure error'
        done
        if [[ $unit == point ]]; then
            WVL_CASE='[1]' expect 3 'record width'
            WVL_CASE='[1,2,3]' expect 3 'record width'
            example='[0,1]'
        elif [[ $unit == bounds ]]; then
            WVL_CASE='[1,2,3,4]' expect 3 'record width'
            example='[0,0,1,0,0]'
        else
            WVL_CASE='[]' expect 0 'passed=1'
            example='[0,0]'
        fi
        sed -e 's/box.first.x/box.last.x/' \
            -e 's/=> point.x;/=> point.y;/' \
            -e 's/return n;/return Math.Min(n,1);/' ../Adapter.cs >Bindings.cs
        dotnet build -c Release --no-restore > build.log
        message="lawCase1 falsified args=[$example]"
        expect 1 "$message"
        blob=$(sed -n 's/^reproduction blob: //p' log)
        test -n "$blob"
        WVL_REPLAY="$blob" WVL_SEED=7331 expect 1 "$message"
        WVL_CASE=$example expect 1 "$message"
        if [[ $unit != list ]]; then
            sed 's/int y)/long y)/' ../Adapter.cs >Bindings.cs
            dotnet build -c Release --no-restore > build.log
            WVL_CASE=$example expect 3 'expected Int32 record fields'
        fi
        echo "$unit shrank to $example and replayed by blob and exact input"
    )
done
sed 's/x :: Int32/x :: Int16/' point.lawspec > mismatch.lawspec
if "$wvl" spec hegel mismatch.lawspec --target clr --bindings Adapter.cs \
        -o mismatch >log 2>&1; then exit 1; fi
test ! -e mismatch
