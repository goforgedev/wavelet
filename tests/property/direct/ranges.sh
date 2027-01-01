#!/usr/bin/env bash
# Keep both implementation and law fixed. Three selected values pass,
# the inclusive range starting at 8 fails at the next integer.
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
cp "$d/identity.lawspec" .
for plan in limits range weighted; do
    sed -e 's/for bridge.capacity/for native.identity/' \
        -e 's/An empty bridge accepts its first call/Native copy preserves its argument/' \
        -e 's/use sizes for slots/use sizes for x/' \
        -e 's/n >= 1 and n <= 8/n >= 8 and n <= 80/' \
        "$d/../../../examples/lawspec/views/canonical/harness/$plan.lawspec" > "$plan.lawspec"
done
sed 's/one of 8/one of 9/' weighted.lawspec > spike.lawspec
cat > Adapter.java <<'JAVA'
public class Adapter {
    public static long copy(long n) {return n==1 || n==2 || n==8 ? n : 0;}
}
JAVA
cat > Adapter.cs <<'CS'
public static class Adapter {
    public static long copy(long n) => n==1 || n==2 || n==8 ? n : 0;
}
CS
cat > Adapter.go <<'GO'
package main

func copy(n int64) int64 {
    if n == 1 || n == 2 || n == 8 {return n}
    return 0
}
GO
echo 'def copy(n): return n if n in (1,2,8) else 0' > Adapter.py
echo 'pub fn copy(n:i32)->i32 { if [1,2,8].contains(&n) {n} else {0} }' > Adapter.rs
echo 'export function copy(n) { return [1n,2n,8n].includes(n) ? n : 0n }' > Adapter.js
sed 's/copy(n)/copy(n: bigint)/' Adapter.js > Adapter.ts
expect() {
    local status=0
    PATH="$path" WVL_CHECK=/missing "${run[@]}" >report 2>&1 || status=$?
    if [[ $status != "$1" ]] || ! grep -Fq "$2" report; then
        cat report
        echo "$engine $domain expected exit $1 and $2, got $status"
        exit 1
    fi
}
verify() (
    local engine=$1 ext=$2 domain=$3
    local project="$engine-$domain"
    "$wvl" spec hegel identity.lawspec --target "$engine" \
        --harness "$domain.lawspec" --bindings "Adapter.$ext" \
        --seed 42 --count 128 -o "$project"
    cd "$project"
    local path=/absent pass='passed=' marker='WVL_CASE=9' blob
    case $engine in
        js|ts)
            if [[ ! -d ../node_modules ]]; then
                cp package.json ..
                (cd ..; npm install --ignore-scripts --no-audit --no-fund)
            fi
            run=("$(command -v node)" test.mjs)
            path=$PATH
            marker='const draw_1 = 9n'
            pass='Hegel passed lawCase1' ;;
        *) native_runner "$engine" ;;
    esac
    export WVL_LAW=lawCase1
    if [[ $domain == limits ]]; then
        grep -Fq '"strategy": "one:1:2:8"' laws.json
        expect 0 "$pass"
    else
        if [[ $domain == spike ]];then
            grep -Fq '"strategy": "one:1:2:1:2:1:2:9:9"' laws.json
        else
            grep -Fq '"strategy": "8:80"' laws.json
        fi
        if [[ $engine == go ]]; then marker='WVL_REPLAY=[9]'; fi
        expect 1 "$marker"
        case $engine in
            js|ts)
                blob=$(sed -n 's/.*reproduceFailure("\([^"]*\)").*/\1/p' report)
                test -n "$blob"
                WVL_SEED=7331 WVL_REPLAY="$blob" expect 1 "$marker" ;;
            go) WVL_REPLAY='[9]' expect 1 "$marker" ;;
            *) WVL_CASE=9 expect 1 "$marker" ;;
        esac
        echo "$engine $domain found 9 and replayed"
    fi
)
for pair in "python py" "rust rs" "go go" "java java" "clr cs" "js js" "ts ts"; do
    read -r engine ext <<< "$pair"
    verify "$engine" "$ext" limits
    verify "$engine" "$ext" range
    verify "$engine" "$ext" spike
done
