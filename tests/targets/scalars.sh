#!/usr/bin/env bash
# Scalar function families are checked before lowering. These tests exercise
# interface selection and independent instantiations in the same program.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB=$PWD/stdlib WVL_REFERENCE=$tmp/absent
cp -R examples/scalars "$tmp/source"
cd "$tmp"
"$wvl" check source/choices.rs.wvl
for view in rs py ml ex lisp law logo; do
    "$wvl" convert source --to "$view" -o "$view"
    "$wvl" format --check "$view"
    "$wvl" check --entry Selector.main "$view"
    test "$("$wvl" run --entry Selector.main "$view")" = 42
    "$wvl" convert "$view" --to rs -o "back-$view"
    test "$("$wvl" run --entry Selector.main "back-$view")" = 42
done
mkdir mixed
cp py/choices.py.wvl ml/main.ml.wvl mixed/
test "$("$wvl" run --entry Selector.main mixed)" = 42


# Exercise inference from arguments and locals, including a binding in a
# specialized function. The fixed Bool parameter supplies no type hint.
mkdir -p inferred flat
for file in source/*.rs.wvl; do
    sed -E 's/::<[[:alpha:], ]+>//g' "$file" > "inferred/${file##*/}"
done
{
    sed -n '/^fn choose/,$p' inferred/choices.rs.wvl
    sed -n '/^fn main/,$p' inferred/main.rs.wvl
} > flat/example.rs.wvl
for view in rs py ml ex lisp law logo; do
    "$wvl" convert flat --to "$view" -o "flat-$view"
    "$wvl" convert inferred --to "$view" -o "implicit-$view"
    test "$("$wvl" run "flat-$view/example.$view.wvl")" = 42
    test "$("$wvl" run --entry Selector.main "implicit-$view")" = 42
done
echo 'Inferred calls in flat files and modules passed in all seven views'

mkdir siblings
cp flat/example.rs.wvl siblings/combined
sed '/^fn main/,$d' siblings/combined > siblings/helpers.rs.wvl
sed -n '/^fn main/,$p' siblings/combined > siblings/main.rs.wvl
test "$("$wvl" run siblings/main.rs.wvl)" = 42
sed -n '/^fn main/,$p' source/main.rs.wvl > siblings/main.rs.wvl
test "$("$wvl" run siblings/main.rs.wvl)" = 42

# A module-local family must not expand an unrelated import.
mkdir ordinary
cp source/choices.rs.wvl ordinary/
cat > ordinary/main.rs.wvl <<'WVL'
module Other
export main,choose
fn choose(x:Int)->Int{x+1}
fn main()->Int{choose(41)}
WVL
test "$("$wvl" run --entry Other.main ordinary)" = 42

mkdir rejected
refuse() {
    local reason=$1
    shift
    if "$wvl" "$@" > report 2>&1; then
        echo "unexpected success for $*" >&2
        exit 1
    fi
    grep -Eq "$reason" report || { cat report >&2; exit 1; }
    test ! -e artifact
}
bad() {
    printf 'module Bad\nexport main\n%s\n' "$2" > rejected/bad.rs.wvl
    refuse "$1" check rejected
    refuse "$1" build --target go --entry Bad.main rejected -o artifact
}
id='fn id<T>(x:T)->T{x}'
bad 'cannot infer scalar type argument' 'fn tag<T>(n:Int)->Int{n}
fn main()->Int{tag(42)}'
bad 'expected Int' 'fn first<T>(x:T,y:T)->T{x}
fn main()->Int{first(42,false)}'
bad 'expected Int' "$id fn main()->Int{id(id(true))}"
bad 'expected Bool' 'fn id<T>(x:T)->T{0} fn main()->Int{42}'
bad 'expected Int' "$id fn main()->Int{id::<Int>(false)}"
bad 'expected Int' "$id fn main()->Int{id::<Bool>(false)}"
bad 'expected Text' "$id fn main()->Int{id::<Text>(42)}"
bad 'unknown value' "$id fn main()->Int{id::<Missing>(42)}"
bad 'conflicting scalar family' "$id fn id(x:Int)->Int{x} fn main()->Int{42}"
bad 'uppercase type parameter' 'fn id<Int>(x:Int)->Int{x} fn main()->Int{42}'
bad 'undeclared effects' 'fn id<T>(x:T)->T needs {Console}{x}
fn main()->Int{id::<Int>(42)}'

# Both parameters vary independently. Checking only the diagonal
# Int/Int, Bool/Bool and Char/Char would accept the wrong projection.
pair='fn fst<A,B>(x:A,y:B)->A{x}'
bad 'expected Int' 'fn fst<A,B>(x:A,y:B)->A{y} fn main()->Int{42}'
bad 'distinct uppercase' 'fn fst<A,A>(x:A,y:A)->A{x} fn main()->Int{42}'
bad 'distinct uppercase' 'fn fst<A,b>(x:A,y:b)->A{x} fn main()->Int{42}'
bad 'expected >' 'fn fst<A,B,C>(x:A,y:B,z:C)->A{x} fn main()->Int{42}'
bad 'conflicting scalar family' "$pair fn fst<T>(x:T)->T{x} fn main()->Int{42}"
bad 'cannot infer scalar type argument' 'fn tag<A,B>(x:A,y:Int)->A{x}
fn main()->Int{tag(42,0)}'
bad 'type argument|unknown value' "$pair fn main()->Int{fst::<Int>(42,true)}"
bad 'expected Text' "$pair fn main()->Int{fst::<Int,Text>(42,true)}"
bad 'expected Bool' "$pair fn main()->Int{fst::<Int,Bool>(42,1)}"
bad 'expected Int' "$pair fn main()->Int{fst(true,42)}"
bad 'expected Int' 'fn choose<A,B>(x:A,y:B,z:A)->A{x}
fn main()->Int{choose(42,false,true)}'
bad 'undeclared effects' 'fn fst<A,B>(x:A,y:B)->A needs {Console}{x}
fn main()->Int{fst(42,true)}'

mkdir closed
cp source/main.rs.wvl closed/
sed '/^    choose,$/d' source/choices.rs.wvl > closed/choices.rs.wvl
refuse 'private|not exported' check closed

mkdir mutation
cp source/main.rs.wvl mutation/
sed 's/(valid, candidate, fallback)/(valid, fallback, fallback)/' \
    source/choices.rs.wvl > mutation/choices.rs.wvl
test "$("$wvl" run --entry Selector.main mutation)" = 0
echo 'Scalar declarations, imports, bodies and seven views passed'

for target in js ts go wasm beam jvm clr arm64-macos x86_64-linux; do
    test "$("$wvl" run --target "$target" --entry Selector.main source)" = 42
    test "$("$wvl" run --target "$target" --entry Selector.main inferred)" = 42
    echo "$target explicit and inferred scalar families passed"
done

# Mix an inferred Unicode key and a Text value in both argument orders.
# Reject a different key with the same prefix. No implicit normalization.
mkdir labels
cp source/choices.rs.wvl labels
cat > labels/main.rs.wvl <<'WVL'
module Labels
import Choices (choose, lookup, lookupOr)
export main
fn main() -> Text {
    let key = choose(true, "é📚", "unused");
    let n = lookup(key, "é📚", 42, 0);
    let label = lookupOr::<Text, Int>("unknown", n, 42, "目录");
    lookup("é", key, "wrong prefix", label)
}
WVL
for view in rs py ml ex lisp law logo; do
    "$wvl" convert labels --to "$view" -o "labels-$view"
    test "$("$wvl" run --entry Labels.main "labels-$view")" = 目录
done
for target in ts go beam jvm clr; do
    test "$("$wvl" run --target "$target" --entry Labels.main labels)" = 目录
done
for target in wasm arm64-macos x86_64-linux; do
    refuse 'unsupported signature' build --target "$target" \
        --entry Labels.main labels -o artifact
done
echo 'Text inference, explicit applications and unsupported targets passed'
