#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
"$wvl" compile ViewReplayTest.main stdlib/compiler/{bytes,tokens,types}.rs.wvl \
    compiler/parser/*.rs.wvl compiler/scanner/{tree,lex}.rs.wvl \
    compiler/views/{stream,infix,decl,prefix,logo,lisp,extra,unit}.rs.wvl \
    compiler/symbols/table.rs.wvl compiler/resolve/{scope,imports}.rs.wvl \
    compiler/driver/{files,links,run,flat}.rs.wvl compiler/format/*.rs.wvl \
    compiler/convert/*.rs.wvl compiler/kernel/{term,reduce,infer,replay}.rs.wvl \
    compiler/kernel/{boolean,vector,views,boolean_views,vector_views}.rs.wvl \
    tests/verify/kernel_views.rs.wvl -o "$tmp/check.cjs"
mkdir "$tmp/src"
cp tests/verify/{flag,vector_values,other_index}.rs.wvl "$tmp/src/"
cd "$tmp"
sed 's/!denied/denied/' src/flag.rs.wvl >src/false.rs.wvl
sed 's/result == (left && !right)/result == left/;s/!denied/left/' src/flag.rs.wvl >src/changed.rs.wvl
sed 's/Items_set(xs, i, x)/Items_set(xs, i, y)/' src/vector_values.rs.wvl >src/wrong.rs.wvl
sed 's/Items_set(xs, i, x)/Items_set(xs, i, y)/;s/Items_get(result, i) == x/Items_get(result, i) == y/' src/vector_values.rs.wvl >src/other.rs.wvl
# The first variant reads the wrong position. The second is a valid
# restriction to one order, which must change the proof.
sed 's/Items_set(xs, i, x), j/Items_set(xs, i, x), i/' src/other_index.rs.wvl >src/touched.rs.wvl
sed 's/i != j/i < j/' src/other_index.rs.wvl >src/ordered.rs.wvl
echo '{"version":1,"readers":{"input":"pair"}}' >allow.json
check() {
    local base=flag result
    if [[ $1 == V ]]; then base=vector_values; fi
    if [[ $1 == R ]]; then base=other_index; fi
    { printf '%s%s\0' "$1" "$2"; cat "src/$base.rs.wvl"; printf '\0'; cat "$3"; } >pair
    result=$(node --stack-size=4000 check.cjs --grants allow.json)
    test "$result" = "$4" || { echo "view $2 source $3 got $result expected $4" >&2; exit 1; }
}
for view in rs py ml ex lisp law logo; do
    "$wvl" convert src --to "$view" -o "$view" >log
    check B "$view" "$view/flag.$view.wvl" 42
    check V "$view" "$view/vector_values.$view.wvl" 42
    check B "$view" "$view/false.$view.wvl" 1
    check V "$view" "$view/wrong.$view.wvl" 1
    check B "$view" "$view/changed.$view.wvl" 2
    check V "$view" "$view/other.$view.wvl" 2
    check R "$view" "$view/other_index.$view.wvl" 42
    check R "$view" "$view/touched.$view.wvl" 1
    check R "$view" "$view/ordered.$view.wvl" 2
    echo "$view replayed Boolean, vector and scalar claims, caught errors and guard drift"
done
check B unknown src/flag.rs.wvl 1
check V unknown src/vector_values.rs.wvl 1
check B py src/flag.rs.wvl 1
check V rs py/vector_values.py.wvl 1
{ printf '#\377\n'; cat py/flag.py.wvl; } >invalid
check B py invalid 1
