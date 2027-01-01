#!/usr/bin/env bash
# Exercise the typed branch and distinguish exhausted generation from a
# failing implementation. Every adapter traps if the guard is evaluated late.
set -euo pipefail
wvl=$1
d=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export CARGO_TARGET_DIR=${CARGO_TARGET_DIR:-"$tmp/target"}
export GOWORK=off WVL_REFERENCE=$tmp/disabled
export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
unset WVL_LAW WVL_CASE WVL_REPLAY WVL_SEED WVL_COUNT
cd "$tmp"
sed 's/b :: Box/b :: Box where b.first.x <= b.last.x/' \
    "$d/bounds.lawspec" > ordered.lawspec
sed 's/b.first.x <= b.last.x/b.first.x < b.first.x/' \
    ordered.lawspec > empty.lawspec
cat >Adapter.java <<'JAVA'
record Point(int x, int y) {}
record Box(Point first, Point last, int depth) {}
class Adapter {
    static int left(Box b) {
        if (b.first().x() > b.last().x()) throw new AssertionError("late guard");
        return b.first().x();
    }
}
JAVA
cat >Adapter.cs <<'CS'
public record Point(int x, int y);
public record Box(Point first, Point last, int depth);
public static class Adapter {
    public static int left(Box b) => b.first.x <= b.last.x ?
        b.first.x : throw new System.Exception("late guard");
}
CS
cat >Adapter.go <<'GO'
package main
type Point struct {x, y int32}
type Box struct {first, last Point; depth int32}
func left(b Box) int32 {
    if b.first.x > b.last.x { panic("late guard") }
    return b.first.x
}
GO
cat >Adapter.py <<'PY'
from dataclasses import dataclass

@dataclass
class Point:
    x: int
    y: int

@dataclass
class Box:
    first: Point
    last: Point
    depth: int

def left(b):
    if b.first.x > b.last.x:
        raise ValueError("late guard")
    return b.first.x
PY
cat >Adapter.rs <<'RS'
pub struct Point { pub x: i32, pub y: i32 }
pub struct Box { pub first: Point, pub last: Point, pub depth: i32 }
pub fn left(b: Box) -> i32 {
    let _ = (b.first.y, b.last.y, b.depth);
    assert!(b.first.x <= b.last.x, "late guard");
    b.first.x
}
RS
verify() (
    local engine=$1 ext=$2 domain=$3 code=0
    local project="$engine-$domain"
    "$wvl" spec hegel "$domain.lawspec" --target "$engine" \
        --bindings "Adapter.$ext" --seed 42 --count 100 -o "$project"
    cd "$project"
    case "$engine" in
        rust)
            cargo build --quiet
            run=("$CARGO_TARGET_DIR/debug/wavelet-hegel") ;;
        python) run=("$PYTHON" -B runner.py) ;;
        go)
            go test -mod=readonly -c -o check .
            run=(./check -test.v) ;;
        clr)
            dotnet build -c Release > build.log || { cat build.log; exit 1; }
            run=("$(command -v dotnet)" bin/Release/net10.0/HegelTest.dll) ;;
        java)
            mvn -q -B org.apache.maven.plugins:maven-dependency-plugin:3.8.1:build-classpath \
                -Dmdep.outputFile=classpath
            cp=".:$(cat classpath)"
            javac -proc:none -cp "$cp" ./*.java
            run=("$(command -v java)" --enable-native-access=ALL-UNNAMED \
                -cp "$cp" NativeLawCheck) ;;
        *) exit 1 ;;
    esac
    PATH=/absent WVL_CHECK=/missing "${run[@]}" >report 2>&1 || code=$?
    if grep -Fq 'late guard' report; then cat report; exit 1; fi
    if [[ $domain == ordered ]]; then
        if [[ $code != 0 ]] || ! grep -q 'passed=100' report; then
            cat report; exit 1
        fi
    else
        if [[ $code == 0 ]] || grep -Eq 'passed=|falsified' report ||
            ! grep -Eiq 'FilterTooMuch|filtering out too many|Unsatisfiable' report; then
            cat report; exit 1
        fi
    fi
    echo "$engine $domain passed"
)
for pair in "python py" "rust rs" "go go" "java java" "clr cs"; do
    read -r engine ext <<< "$pair"
    verify "$engine" "$ext" ordered
    verify "$engine" "$ext" empty
done
