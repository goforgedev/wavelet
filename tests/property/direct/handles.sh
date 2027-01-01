#!/usr/bin/env bash
# Only generator inputs cross the host boundary. Each binding chooses its
# own representation and deliberately exposes no record projection.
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
cp "$d/ticket.lawspec" .
sed 's/read t >= 0/read t = 0/' ticket.lawspec > false.lawspec
sed 's/Int32/Int64/' ticket.lawspec > wrong.lawspec
cat > Adapter.java <<'JAVA'
final class Ticket {
    private final int n;
    Ticket(long i, long s) { n=i>=0 && s>=0 ? 1 : 0; }
    int value() { return n; }
}
public class Adapter {
    static Ticket lawDraw_Ticket(long i, long s) { return new Ticket(i,s); }
    static int read(Ticket t) { return t.value(); }
}
JAVA
cat > Adapter.cs <<'CS'
public sealed class Ticket(long i, long s) {
    internal int Value() => i>=0 && s>=0 ? 1 : 0;
}
public static class Adapter {
    public static Ticket lawDraw_Ticket(long i, long s) => new Ticket(i,s);
    public static int read(Ticket t) => t.Value();
}
CS
cat > Adapter.go <<'GO'
package main
type Ticket struct { accepted bool }
func lawDraw_Ticket(i, s int64) Ticket { return Ticket{i>=0 && s>=0} }
func read(t Ticket) int32 { if t.accepted {return 1}; return 0 }
GO
cat > Adapter.py <<'PY'
class Ticket:
    def __init__(self, i, s):
        self.valid = i >= 0 and s >= 0
def lawDraw_Ticket(i, s):
    return Ticket(i, s)
def read(t):
    return int(t.valid)
PY
cat > Adapter.rs <<'RS'
#![allow(non_snake_case)]
pub struct Ticket(bool);
pub fn lawDraw_Ticket(i: i64, s: i64) -> Ticket { Ticket(i>=0 && s>=0) }
pub fn read(t: Ticket) -> i32 { i32::from(t.0) }
RS
source "$d/runner.sh"
if (( $# == 0 )); then set -- python:py rust:rs go:go clr:cs java:java; fi
for spec in "$@"; do
    target=${spec%:*}
    args=(--target "$target" --bindings "Adapter.${spec#*:}" --seed 42 --count 64)
    if "$wvl" spec hegel wrong.lawspec "${args[@]}" -o refused >bad 2>&1; then
        echo "Admitted wrong observation width"; exit 1
    fi
    test ! -e refused
    for name in ticket false; do
        "$wvl" spec hegel "$name.lawspec" "${args[@]}" -o "$target-$name"
        (
            cd "$target-$name"
            grep -Fq 'drawSeed' laws.json
            native_runner "$target"
            if [[ $name == ticket ]]; then
                PATH=/absent "${run[@]}" >out 2>&1 || { cat out; exit 1; }
                grep -F 'passed=64' out
            else
                if PATH=/absent "${run[@]}" >out 2>&1; then exit 1; fi
                grep -F 'falsified' out | grep -F '[0,0]' || { cat out; exit 1; }
                if [[ $target == go ]]; then
                    export WVL_REPLAY='[[0,0]]'
                else
                    export WVL_CASE='[0,0]'
                fi
                if PATH=/absent WVL_LAW=lawCase1 "${run[@]}" >out 2>&1; then exit 1; fi
                grep -F '[0,0]' out || { cat out; exit 1; }
            fi
        )
    done
    echo "$target opaque draws, shrink and replay passed"
done
