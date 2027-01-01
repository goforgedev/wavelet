#!/usr/bin/env bash
# Compare the register boundary, stack alignment, nesting and recursion.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled" WVL_STDLIB="$PWD/stdlib"
cd "$work"
python3 - <<'PY'
from pathlib import Path
def args(n):
    return ', '.join(f'x{i}: Int' for i in range(1,n+1))
def nums(n):
    return ', '.join(map(str,range(1,n+1)))
def fn(n):
    total=' + '.join(f'x{i} * {i}' for i in range(1,n+1))
    return f'fn f{n}({args(n)}) -> Int {{ {total} }}'
def program(ns):
    return 'module Many\nexport main\n' + '\n'.join(map(fn,ns))
ns=[6,7,8,9,10,13,64]
cases=[f'f{n}({nums(n)}) == {sum(i*i for i in range(1,n+1))}' for n in ns]
src=program(ns)+"""
fn step(n:Int,a:Int,b:Int,c:Int,d:Int,e:Int,f:Int,g:Int,h:Int) -> Int {
    if n == 0 { f8(a,b,c,d,e,f,g,h) }
    else { step(n-1,b,c,d,e,f,g,h,a) }
}
fn mark(n:Int) -> Int needs { Console } { let u=print(n); n }
fn main() -> Int needs { Console } {
    let r=f9(mark(1),2,3,4,5,6,mark(7),8,f7(1,2,3,4,5,6,mark(7)));
    if r == 1464 && step(64,1,2,3,4,5,6,7,8) == 204 &&
""" + ' && '.join(cases) + ' {42} else {0}\n}\n'
Path("wide.rs.wvl").write_text(src)
Path("too.rs.wvl").write_text(program([65])+
  f'\nfn main() -> Int {{ f65({nums(65)}) }}\n')
PY
"$wvl" format wide.rs.wvl too.rs.wvl
for target in js arm64-macos x86_64-linux; do
    result=$("$wvl" run --target "$target" wide.rs.wvl)
    echo "$target $result"
    test "$result" = $'1\n7\n7\n42'
    if [[ "$target" != js ]]; then
        if "$wvl" build --target "$target" too.rs.wvl -o too >log 2>&1; then
            exit 1
        fi
        grep -F "native limit exceeded" log
        test ! -e too
    fi
done
