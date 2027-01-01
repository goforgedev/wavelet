#!/usr/bin/env bash
# Two fixed fields and one list in a nested record. The list precedes
# the last fixed field in constructor order.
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
cp "$d/batch.lawspec" .
sed 's/width p = prelude.length p.rows.items/width p = 0/g' \
    batch.lawspec > false.lawspec
sed 's/kind :: Int32/kind :: List Int32/;s/ where p.offset <= p.rows.kind//' \
    batch.lawspec > two.lawspec
"$wvl" spec check two.lawspec
cat > Adapter.java <<'JAVA'
record Rows(java.util.List<Integer> items, int kind) {}
record Batch(int offset, Rows rows) {}
class Adapter {
    static int width(Batch b) {
        if (b.offset() > b.rows().kind()) throw new AssertionError("late guard");
        return b.rows().items().size();
    }
}
JAVA
cat > Adapter.cs <<'CS'
public record Rows(int[] items, int kind);
public record Batch(int offset, Rows rows);
public static class Adapter {
    public static int width(Batch b) {
        if (b.offset > b.rows.kind) throw new System.Exception("late guard");
        System.Array.Clear(b.rows.items);
        return b.rows.items.Length;
    }
}
CS
cat > Adapter.go <<'GO'
package main
type Rows struct {items []int32; kind int32}
type Batch struct {offset int32; rows Rows}
func width(b Batch) int32 {
    if b.offset > b.rows.kind { panic("late guard") }
    n := len(b.rows.items)
    clear(b.rows.items)
    return int32(n)
}
GO
cat > Adapter.py <<'PYTHON'
from dataclasses import dataclass

@dataclass
class Rows:
    items: list[int]
    kind: int

@dataclass
class Batch:
    offset: int
    rows: Rows

def width(b):
    assert b.offset <= b.rows.kind, "late guard"
    n = len(b.rows.items)
    b.rows.items.clear()
    return n
PYTHON
cat > Adapter.rs <<'RS'
pub struct Rows { pub items: Vec<i32>, pub kind: i32 }
pub struct Batch { pub offset: i32, pub rows: Rows }
pub fn width(b: Batch) -> i32 {
    assert!(b.offset <= b.rows.kind, "late guard");
    b.rows.items.len() as i32
}
RS
# A failing process counts only if it reports the right failure.
expect() {
    local expected=$1 reason=$2 status=0
    PATH=/absent WVL_CHECK=/missing "${run[@]}" >report 2>&1 || status=$?
    if [[ $status != "$expected" ]] || grep -Fq 'late guard' report ||
        ! grep -Fq "$reason" report; then
        cat report
        echo "$engine $domain expected exit $expected and $reason, got $status"
        exit 1
    fi
}
verify() (
    local engine=$1 ext=$2 domain=$3
    local project="$engine-$domain"
    "$wvl" spec hegel "$domain.lawspec" --target "$engine" \
        --bindings "Adapter.$ext" --seed 42 --count 128 -o "$project"
    cd "$project"
    grep -Fq '"rows.items[]"' laws.json
    native_runner "$engine"
    export WVL_LAW=lawCase1
    local small='[0,0,0]' high bad marker
    high=$(printf '0,%.0s' {1..34})
    high="[$(echo "$high" | sed 's/,$//')]"
    if [[ $domain == batch ]]; then
        expect 0 'passed=128'
        if [[ $engine == java || $engine == clr ]]; then
            WVL_CASE='[-2147483648,2147483647]' expect 0 'passed=1'
            WVL_CASE="$high" expect 0 'passed=1'
        fi
    else
        case $engine in
            go) marker="falsified lawCase1 WVL_REPLAY=[$small]" ;;
            clr) marker="lawCase1 falsified args=[$small]" ;;
            *) marker="WVL_CASE=$small" ;;
        esac
        expect 1 "$marker"
        if [[ $engine == java || $engine == clr ]]; then
            local blob
            blob=$(sed -n 's/^reproduction blob: //p' report)
            test -n "$blob"
            WVL_SEED=7331 WVL_REPLAY="$blob" expect 1 "$marker"
        fi
        if [[ $engine == go ]]; then
            WVL_REPLAY="[$small]" expect 1 "$marker"
        else
            WVL_CASE="$small" expect 1 "$marker"
        fi
        for bad in '[0]' "$(echo "$high" | sed 's/]/,0]/')"; do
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
    if "$wvl" spec hegel two.lawspec --target "$engine" \
        --bindings "Adapter.$ext" -o invalid >refusal 2>&1; then
        echo 'accepted a second unframed list' >&2
        exit 1
    fi
    grep -q 'Int32 record' refusal
    test ! -e invalid
    verify "$engine" "$ext" batch
    verify "$engine" "$ext" false
done
