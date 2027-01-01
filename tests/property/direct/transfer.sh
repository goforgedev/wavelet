#!/usr/bin/env bash
# Both variable lists occur in the same nested record type. There are
# no scalar fields. Reject malformed frames before the user can run.
set -euo pipefail
wvl=$1
d=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export CARGO_TARGET_DIR=${CARGO_TARGET_DIR:-"$tmp/target"}
export GOWORK=off WVL_REFERENCE=$tmp/disabled
export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
unset WVL_LAW WVL_CASE WVL_REPLAY WVL_SEED WVL_COUNT
source "$d/runner.sh"
cd "$tmp"
cp "$d/transfer.lawspec" .
sed 's/width p = prelude.length p.finalRows.ids/width p = 0/' \
    transfer.lawspec > false.lawspec
sed '/prior :: Rows/a\
  extra :: Rows
' transfer.lawspec > three.lawspec
"$wvl" spec check three.lawspec
source "$d/transfer-bindings.sh"
expect() {
    local status=0
    PATH=/absent WVL_CHECK=/missing "${run[@]}" >report 2>&1 || status=$?
    if [[ $status != "$1" ]] || grep -Fq 'late guard' report ||
        ! grep -Fq "$2" report; then
        cat report
        echo "$engine $domain expected exit $1 and $2, got $status"
        exit 1
    fi
}
verify() (
    local engine=$1 ext=$2 domain=$3
    local project="$engine-$domain"
    "$wvl" spec hegel "$domain.lawspec" --target "$engine" \
        --bindings "Adapter.$ext" --seed 42 --count 128 -o "$project"
    cd "$project"
    grep -Fq '"prior.ids[]"' laws.json
    grep -Fq '"finalRows.ids[]"' laws.json
    native_runner "$engine"
    export WVL_LAW=lawCase1
    if [[ $domain == transfer ]]; then
        expect 0 'passed=128'
    else
        case $engine in
            go) marker='WVL_REPLAY=[[0,0]]' ;;
            clr) marker='lawCase1 falsified args=[[0,0]]' ;;
            *) marker='WVL_CASE=[0,0]' ;;
        esac
        expect 1 "$marker"
        high="[32$(printf ',1%.0s' {1..64})]"
        for sample in '[0,0]' '[1,-2,17]' "$high"; do
            if [[ $engine == go ]]; then
                WVL_REPLAY="[$sample]" expect 1 "WVL_REPLAY=[$sample]"
            else
                WVL_CASE="$sample" expect 1 "$sample"
            fi
        done
        for bad in '[]' '[-1,0]' '[2,1]' '[33]' "[0$(printf ',1%.0s' {1..33})]"; do
            case $engine in
                go) WVL_REPLAY="[$bad]" expect 1 'invalid Int32 array' ;;
                java) WVL_CASE="$bad" expect 3 'infrastructure error' ;;
                clr) WVL_CASE="$bad" expect 3 'record width' ;;
                *) WVL_CASE="$bad" expect 3 'invalid shape' ;;
            esac
        done
    fi
    echo "$engine $domain passed"
)
for pair in "python py" "rust rs" "go go" "java java" "clr cs"; do
    read -r engine ext <<< "$pair"
    if "$wvl" spec hegel three.lawspec --target "$engine" \
        --bindings "Adapter.$ext" -o invalid >refusal 2>&1; then
        echo 'accepted a third list' >&2
        exit 1
    fi
    grep -q 'Int32 record' refusal
    test ! -e invalid
    verify "$engine" "$ext" transfer
    verify "$engine" "$ext" false
done
