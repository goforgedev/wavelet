#!/usr/bin/env bash
# The implementation accepts exactly the narrower plan's three-item
# shape. Widening the plan adds a repeated pair that it miscounts.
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
cp "$d/list.lawspec" .
sed -e 's/for example.order/for native.length/' \
    -e 's/Sorting preserves every occurrence/Size agrees with the checked list length/' \
    -e 's/use rows for xs/use rows for p/' \
    -e 's/one of \[\].*/one of [x, y, x], [y, x, x]/' \
    "$d/../../../examples/lawspec/views/canonical/sorting/inputs.lawspec" > small.lawspec
sed 's/\[y, x, x\]/[y, x, x], [x, x]/' small.lawspec > wide.lawspec
cat > Adapter.java <<'JAVA'
class Adapter {
    static int size(java.util.List<Integer> x) {
        if (x.size()==2 && x.get(0).equals(x.get(1))) return 1;
        if (x.size()!=3) throw new AssertionError("outside plan");
        int a=x.get(0), b=x.get(1), c=x.get(2);
        if (c < -20 || c > 20 ||
            !(a==c && b>=-1 && b<=1 || b==c && a>=-1 && a<=1))
            throw new AssertionError("outside plan");
        return 3;
    }
}
JAVA
cat > Adapter.cs <<'CS'
public static class Adapter {
    public static int size(int[] x) {
        if (x.Length==2 && x[0]==x[1]) return 1;
        if (x.Length!=3) throw new System.Exception("outside plan");
        int a=x[0], b=x[1], c=x[2];
        if (c < -20 || c > 20 ||
            !(a==c && b>=-1 && b<=1 || b==c && a>=-1 && a<=1))
            throw new System.Exception("outside plan");
        return 3;
    }
}
CS
cat > Adapter.go <<'GO'
package main

func size(x []int32) int32 {
    if len(x)==2 && x[0]==x[1] { return 1 }
    if len(x)!=3 { panic("outside plan") }
    a,b,c := x[0], x[1], x[2]
    if c < -20 || c > 20 ||
        !(a==c && b>=-1 && b<=1 || b==c && a>=-1 && a<=1) {
        panic("outside plan")
    }
    return 3
}
GO
cat > Adapter.py <<'PY'
def size(x):
    if len(x)==2 and x[0]==x[1]:
        return 1
    a,b,c = x
    assert -20 <= c <= 20, "outside plan"
    assert a==c and -1<=b<=1 or b==c and -1<=a<=1, "outside plan"
    return 3
PY
cat > Adapter.rs <<'RS'
pub fn size(x: &[i32]) -> i32 {
    if x.len()==2 && x[0]==x[1] { return 1 }
    let &[a,b,c]=x else { panic!("outside plan") };
    assert!((-20..=20).contains(&c), "outside plan");
    assert!(a==c && (-1..=1).contains(&b) ||
            b==c && (-1..=1).contains(&a), "outside plan");
    3
}
RS
expect() {
    local expected=$1 reason=$2 status=0
    PATH=/absent WVL_CHECK=/missing "${run[@]}" >report 2>&1 || status=$?
    if [[ $status != "$expected" ]] || grep -Fq 'outside plan' report ||
        ! grep -Fq "$reason" report; then
        cat report
        echo "$engine $domain expected exit $expected and $reason, got $status"
        exit 1
    fi
}
verify() (
    local engine=$1 ext=$2 domain=$3
    local project="$engine-$domain"
    "$wvl" spec hegel list.lawspec --target "$engine" \
        --harness "$domain.lawspec" --bindings "Adapter.$ext" \
        --seed 42 --count 128 -o "$project"
    cd "$project"
    grep -Fq '"strategy": "-20:20~one:0:1:-1~pick~' laws.json
    native_runner "$engine"
    export WVL_LAW=lawCase1
    local small='[0,0]' marker
    if [[ $domain == small ]]; then
        expect 0 'passed=128'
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
        echo "$engine repeated pair shrank to $small and replayed"
    fi
)
for pair in "python py" "rust rs" "go go" "java java" "clr cs"; do
    read -r engine ext <<< "$pair"
    verify "$engine" "$ext" small
    verify "$engine" "$ext" wide
done
