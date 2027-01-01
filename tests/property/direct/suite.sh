#!/usr/bin/env bash
# One passing guarded law and one falsification in the same checked unit.
set -euo pipefail
wvl=$(command -v "${1:?pass the compiler}"); shift
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl;; esac
d=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB=$(cd "$d/../../../stdlib" && pwd)
export CARGO_TARGET_DIR=${CARGO_TARGET_DIR:-"$tmp/target"}
export GOWORK=off WVL_REFERENCE=$tmp/disabled
export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
unset WVL_LAW WVL_CASE WVL_REPLAY WVL_SEED WVL_COUNT
cd "$tmp"
source "$d/transfer-bindings.sh"
sed '/^end unit/d' "$d/transfer.lawspec" > multi.lawspec
cat >>multi.lawspec <<'UNIT'
law "|Broken width| is
  definition:
    for all (p :: Transfer where prelude.length p.prior.ids <= prelude.length p.finalRows.ids) =>
      width p = 0
    end for all
  end definition
end law
end unit
UNIT
sed 's/width p = 0/width p + 1 = 0/' multi.lawspec > unsupported.lawspec
"$wvl" spec check unsupported.lawspec
if (( $# == 0 )); then set -- python:py rust:rs go:go clr:cs java:java; fi
for spec in "$@"; do
    target=${spec%:*}
    args=(--target "$target" --bindings "Adapter.${spec#*:}" --seed 42 --count 64)
    "$wvl" spec hegel multi.lawspec "${args[@]}" -o "$target"
    run="$target/test.sh"
    grep -Fq 'Broken width' "$target/laws.json"
    grep -Fq '"key": "lawCase2"' "$target/lawCase2/laws.json"
    if bash "$run" >out 2>&1; then exit 1; fi
    grep -F 'passed=64' out || { cat out; exit 1; }
    grep -F 'Checking lawCase2' out
    grep -F 'falsified' out | grep -F '[0,0]' || { cat out; exit 1; }
    if WVL_LAW=lawCase9 bash "$run" >invalid 2>&1; then exit 1; fi
    grep -Fq 'unknown WVL_LAW' invalid
    if WVL_CASE='[0,0]' bash "$run" >invalid 2>&1; then exit 1; fi
    grep -Fq 'select WVL_LAW' invalid
    if [[ $target == go ]]; then
        replay='WVL_REPLAY=[[0,0]]'
    else
        replay='WVL_CASE=[0,0]'
    fi
    if env WVL_LAW=lawCase2 "$replay" bash "$run" >replayed 2>&1; then exit 1; fi
    if grep -Fq 'Checking lawCase1' replayed; then exit 1; fi
    grep -F '[0,0]' replayed || { cat replayed; exit 1; }
    if "$wvl" spec hegel unsupported.lawspec "${args[@]}" -o refused >bad 2>&1; then
        echo "Skipped unsupported second law on $target"; exit 1
    fi
    grep -F 'lawCase2' bad
    test ! -e refused
    echo "$target passed independent native laws, shrink, selection and replay"
done
