#!/usr/bin/env bash
# Compare the register boundary, stack alignment, nesting and recursion.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
if (( $# )); then shift; fi
if (( ! $# )); then set -- js arm64-macos x86_64-linux; fi
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled" WVL_STDLIB="$PWD/stdlib"
cp tests/targets/stamp_frame.rs.wvl "$work/"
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
# Use every outgoing argument slot from a frame near the AArch64
# scaled-offset limit. Pairwise addition keeps the expression tree shallow.
for n in (10, 32, 61, 62):
    terms = ['firstLast('+','.join(str(i+j) for j in range(64))+')'
             for i in range(n)]
    while len(terms) > 1:
        terms = ['('+terms[i]+' + '+terms[i+1]+')' if i+1 < len(terms)
                 else terms[i] for i in range(0,len(terms),2)]
    definition = 'fn firstLast('+args(64)+')->Int{x1*100+x64}'
    body = 'fn main()->Int{'+terms[0]+'}'
    Path(f'frame{n}.rs.wvl').write_text(
        'module Frames\nexport main\n'+definition+'\n'+body+'\n')
PY
"$wvl" format wide.rs.wvl too.rs.wvl
for target do
    result=$("$wvl" run --target "$target" wide.rs.wvl)
    echo "$target $result"
    test "$result" = $'1\n7\n7\n42'
    trace=$("$wvl" run --target "$target" stamp_frame.rs.wvl)
    test "$trace" = $'3\n20\n4\n33\n3\n22\n30\n3\n3\n42'
    for n in 10 32 61; do
        result=$("$wvl" run --target "$target" "frame$n.rs.wvl")
        test "$result" = "$((101 * n * (n-1) / 2 + 63 * n))"
    done
    echo "$target large frames and checked map history passed"
    if [[ "$target" != js ]]; then
        if "$wvl" build --target "$target" frame62.rs.wvl -o overflow >log 2>&1; then
            exit 1
        fi
        grep -F '4040 frame slots' log
        test ! -e overflow
        if "$wvl" build --target "$target" too.rs.wvl -o too >log 2>&1; then
            exit 1
        fi
        grep -F "native limit exceeded" log
        test ! -e too
    fi
done
