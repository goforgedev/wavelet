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
bad 'expected Bool' 'fn id<T>(x:T)->T{0} fn main()->Int{42}'
bad 'expected Int' "$id fn main()->Int{id::<Int>(false)}"
bad 'expected Int' "$id fn main()->Int{id::<Bool>(false)}"
bad 'unknown value' "$id fn main()->Int{id::<Text>(42)}"
bad 'unknown value' "$id fn main()->Int{id::<Missing>(42)}"
bad 'conflicting scalar family' "$id fn id(x:Int)->Int{x} fn main()->Int{42}"
bad 'uppercase type parameter' 'fn id<Int>(x:Int)->Int{x} fn main()->Int{42}'
bad 'undeclared effects' 'fn id<T>(x:T)->T needs {Console}{x}
fn main()->Int{id::<Int>(42)}'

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
    echo "$target scalar families passed"
done
