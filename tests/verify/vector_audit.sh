#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
"$wvl" compile VectorAudit.main stdlib/compiler/bytes.rs.wvl \
    compiler/parser/*.rs.wvl \
    compiler/kernel/{term,reduce,infer,replay,vector}.rs.wvl \
    tests/verify/vector_audit.rs.wvl -o "$tmp/kernel.cjs"
cd "$tmp"
vector='type Bits = Vec<Bool>'
claim='proves { Bits_len(result) == Bits_len(xs) + 1 }'
body='Bits_push(xs,b)'
standard="fn check(xs: Bits, b: Bool)->Bits $claim { $body }"
prefix='requires {i >= 0 && i < Bits_len(xs)} proves { Bits_len(result)==Bits_len(xs)+1 && Bits_get(result,i)==Bits_get(xs,i) }'
emit() {
    printf 'module Audit\nexport main\n%s\nfn main()->Int{42}\n%s\n' "$1" "$2" > probe.rs.wvl
}
accept() {
    emit "$vector" "$1"
    test "$("$wvl" run probe.rs.wvl)" = 42
    test "$(node kernel.cjs < probe.rs.wvl)" = 42
}
reject() {
    local name=$1 why=$2
    emit "$3" "$4"
    if "$wvl" compile Audit.main probe.rs.wvl -o refused.cjs >log 2>&1; then
        echo "$name passed compilation" >&2
        exit 1
    fi
    test ! -e refused.cjs
    grep -Fq "$why" log || { echo "$name" >&2; cat log; exit 1; }
    local answer
    answer=$(node kernel.cjs < probe.rs.wvl)
    test "$answer" = 1 || { echo "$name kernel answer $answer"; exit 1; }
}
accept "$standard"
accept "fn check(xs: Bits,i: Int,b:Bool)->Bits $prefix {$body}"
unsupported='unsupported proof fragment'
bad='unsupported vector proof fragment'
reject shadow-len "$unsupported" "$vector" \
    "fn check(xs: Bits, b: Bool)->Bits $claim { let Bits_len=incorrect; $body }
    fn incorrect(xs:Bits)->Int{0}"
reject shadow-push "$unsupported" "$vector" \
    "fn check(xs: Bits,b:Bool)->Bits $claim { let Bits_push=erase; $body }
    fn erase(xs: Bits,b:Bool)->Bits{xs}"
reject shadow-get "$unsupported" "$vector" \
    "fn check(xs:Bits,i:Int,b:Bool)->Bits $prefix {let Bits_get=wrong; $body}
    fn wrong(xs:Bits,i:Int)->Bool{false}"
reject shadow-set "$unsupported" "$vector" \
    'fn check(xs:Bits,i:Int,b:Bool)->Bits requires { i>=0 && i<Bits_len(xs) }
       proves {Bits_len(result)==Bits_len(xs) && Bits_get(result,i)==b}
       {let Bits_set=erase; Bits_set(xs,i,b)}
     fn erase(xs:Bits,i:Int,b:Bool)->Bits{xs}'
reject shadow-empty "$unsupported" "$vector" \
    'fn check(Bits_empty: Bool, xs: Bits)->Bits proves { Bits_len(result)==Bits_len(xs) } {xs}'
reject projection "$unsupported" 'struct Bits { len:Int }' \
    "$standard
    fn Bits_push(xs:Bits,b:Bool)->Bits{xs}"
reject impostor "$unsupported" 'struct Bits { value:Bool }' \
    "$standard
    fn Bits_push(xs:Bits,b:Bool)->Bits{xs}
    fn Bits_len(xs:Bits)->Int{0}"
reject fake-element "$unsupported" 'struct Data { value:Bool }
type Bits = Vec<Data>' "fn check(xs: Bits,b:Data)->Bits $claim {$body}"
reject effects "$unsupported" "$vector" \
    "fn check(xs:Bits,b:Bool)->Bits needs { Console } $claim { let done=print(42); $body }"
reject effect-value "$unsupported" "$vector" \
    "fn check(xs:Bits,b:Bool)->Bits needs { Console } $claim { Bits_push(xs,emit(b)) }
    fn emit(b:Bool)->Bool needs { Console } {let done=print(1); b}"
reject dead-effect "$unsupported" "$vector" \
    "fn check(xs:Bits,b:Bool)->Bits needs { Console } $claim { if true {$body} else {emit(xs)} }
    fn emit(xs:Bits)->Bits needs { Console } {let done=print(1); xs}"
reject higher-order "$bad" "$vector
type Builder = fn(Bits,Bool)->Bits" \
    "fn check(xs: Bits,b:Bool,f:Builder)->Bits $claim { f(xs,b) }"
reject different-source 'vector length proof failed' "$vector" \
    "fn check(xs:Bits,i:Int,b:Bool,ys:Bits)->Bits $prefix { Bits_push(ys,b) }"
reject mismatched-guard 'guarded input prefix' "$vector" \
    'fn check(xs:Bits,ys:Bits,i:Int,b:Bool)->Bits requires { i >= 0 && i < Bits_len(ys) }
        proves {Bits_len(result)==Bits_len(xs)+1 && Bits_get(result,i)==Bits_get(xs,i)}
        {Bits_push(xs,b)}'
reject absent-guard "$bad" "$vector" \
    'fn check(xs:Bits,i:Int,b:Bool)->Bits proves {Bits_len(result)==Bits_len(xs)+1 && Bits_get(result,i)==Bits_get(xs,i)} {Bits_push(xs,b)}'
reject duplicate-contract "$bad" "$vector" \
    "fn check(xs:Bits,b:Bool)->Bits $claim proves {false} {$body}"
echo 'Proof audit rejected shadowed operations, synthetic records, effects and unsafe reads'
