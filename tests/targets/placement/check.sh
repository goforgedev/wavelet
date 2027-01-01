#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled" WVL_STDLIB="$PWD/stdlib"
d=$PWD/tests/targets/placement
"$wvl" format --check "$d"
mkdir "$work"/{old,new,alias,store}
cp tools/targets/placement_store.erl "$d"/*.erl "$work/"
cp "$d/rate.rs.wvl" "$work/old/"
# The spelling of a private helper must not affect placement. Its behavior must.
sed 's/increment/raised/g' "$d/rate.rs.wvl" >"$work/alias/rate.rs.wvl"
sed 's/base + 3/base + 4/' "$d/rate.rs.wvl" >"$work/new/rate.rs.wvl"
build() {
    local target=$1 entry=$2 name
    name=$(basename "$target")
    shift 2
    "$wvl" build --target live --entry "$entry" "$@" -o "$target"
    node tools/targets/verify-live.mjs "$target" "$target/manifest.json"
    (cd "$target" && erlc -Werror +deterministic "$name.erl")
}
build "$work/bill" Bill.total "$d/bill.rs.wvl"
for version in old alias new; do
    folder="$work/$version"
    build "$folder/rate" Rate.adjust "$folder/rate.rs.wvl"
    build "$folder/checkout" Checkout.quote "$folder/rate.rs.wvl" \
        "$d"/{bill,checkout}.rs.wvl
done
diff -r "$work/old/rate" "$work/alias/rate"
diff -r "$work/old/checkout" "$work/alias/checkout"
cd "$work"
erlc -Werror *.erl
erl +S 2 -noshell -eval 'ok = placement_test:run(), halt().'
if [[ ${WVL_PLACEMENT_CONTAINER:-0} == 1 ]]; then
    node "$d/container.mjs"
fi
