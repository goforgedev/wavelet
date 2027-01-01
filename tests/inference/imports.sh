#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl;; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB=$PWD/stdlib WVL_REFERENCE=$tmp/disabled
cp -R tests/inference/imports "$tmp/"
cd "$tmp"
base=imports/base.rs.wvl
layer=imports/layer.rs.wvl
main=imports/main.rs.wvl
"$wvl" check "$base"
"$wvl" check "$layer" "$base"
"$wvl" check "$main" "$layer" "$base"
test "$("$wvl" run --entry Main.main "$base" "$layer" "$main")" = 42
reject() {
    local message=$1
    shift
    if "$wvl" build --target js --entry Client.main client.rs.wvl "$@" -o out >log 2>&1; then
        echo "Unexpected success $message" >&2; exit 1
    fi
    test ! -e out
    grep -Fq "$message" log || { cat client.rs.wvl log >&2; exit 1; }
}
client() {
    printf 'module Client\n%s\nexport main, trial\nfn trial(x:_)->_ {%s}\nfn main()->Int {42}\n' \
        "$1" "$2" >client.rs.wvl
}
provider() {
    printf 'module Provider\nexport %s\n%s\n' "$1" "$2" >provider.rs.wvl
}
client 'import Provider (f)' 'f(x)'
reject 'missing or private scalar import'
provider other 'fn other()->Bool {true}'
reject 'missing or private scalar import' provider.rs.wvl
provider other 'fn f(x:_)->_ {x}
fn other()->Bool {true}'
reject 'missing or private scalar import' provider.rs.wvl
provider f 'fn f(x:Int)->Int needs {Console} {let done=print(x); x}'
reject 'pure scalar signature' provider.rs.wvl
provider f 'fn f(x:Int)->Int requires {x>0} {x}'
reject 'pure scalar signature' provider.rs.wvl
provider f 'type Owned=linear Int
fn f(x:Owned)->Owned {x}'
reject 'inference needs scalar types' provider.rs.wvl
printf 'module Provider\nimport Client (trial)\nexport f\nfn f(x:_)->_ {trial(x)}\n' >provider.rs.wvl
reject 'cyclic or unresolved imported inference' provider.rs.wvl
client 'import Base (choose)' 'choose(true, 42, false)'
reject 'cannot unify' "$base"
client 'import Base (choose)' 'choose(x, x, 42)'
reject 'cannot unify' "$base"
client 'import Base (flip)' 'identity(x)'
reject 'pure local scalar definition' "$base"
provider identity 'fn identity(x:_)->_ {x}'
client 'import Base (identity)
import Provider (identity)' 'identity(x)'
reject 'ambiguous scalar import' "$base" provider.rs.wvl
# An unused imported effect must not block inference of a neighboring name.
provider 'emit, id' 'fn emit(x:Int)->Int needs {Console} {let done=print(x); x}
fn id(x:_)->_ {x}'
client 'import Provider (emit,id)' 'id(x)'
"$wvl" check client.rs.wvl provider.rs.wvl
client 'import Provider (emit,id)' 'let send = emit; send(x)'
reject 'pure scalar signature' provider.rs.wvl
client 'import Provider (id)' 'let apply = id; apply(x,x)'
reject 'inference arity mismatch' provider.rs.wvl
client 'import Provider (id)' 'let apply = id; apply'
reject 'cannot infer this expression' provider.rs.wvl
client 'import Provider (id)' 'let apply = id; let apply = x; apply(x)'
reject 'duplicate inference binding' provider.rs.wvl
client 'import Provider (id)' 'let id = id; id(x)'
reject 'conflicting inference alias' provider.rs.wvl
client 'import Provider (id)' 'let apply = id; let recurse = trial; recurse(apply(x))'
reject 'ambiguous result type' provider.rs.wvl
# A caller must not supply an ambiguity in a provider's exported type.
provider f 'fn f(x:_)->_ {f(x)}'
client 'import Provider (f)' 'f(x) + 1'
reject 'ambiguous result type' provider.rs.wvl
# Same spelling in distinct providers. Only the selected one may inform a call.
provider identity 'fn identity(x:Int)->Int {x+1}'
client 'import Provider (identity)' 'identity(true)'
reject 'cannot unify' "$base" provider.rs.wvl
# An ordinary nominal underscore, declared or imported, stays a type name.
provider '_, readValue' 'struct _ { x:Int }
fn readValue(v:_) -> Int { __x(v) }'
cat >client.rs.wvl <<'WVL'
module Client
import Provider (_,readValue)
export main
fn test(x:_) -> Int {readValue(x)}
fn main()->Int {test(_(42))}
WVL
test "$("$wvl" run --entry Client.main client.rs.wvl provider.rs.wvl)" = 42
for d in rs py ml logo law lisp ex; do
    "$wvl" convert imports --to "$d" -o "$d"
    test "$("$wvl" run --entry Main.main "$d")" = 42
done
for t in js ts go beam jvm clr wasm arm64-macos x86_64-linux; do
    test "$("$wvl" run --target "$t" --entry Main.main imports)" = 42
done
echo 'Imported scalar inference passed seven views, nine targets and nineteen refusals.'
