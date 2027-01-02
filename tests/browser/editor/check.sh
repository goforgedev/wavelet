#!/usr/bin/env bash
set -euo pipefail
: "${WVL_PLAYWRIGHT:?Set WVL_PLAYWRIGHT to the Playwright module directory}"
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
d=tests/browser/editor
lib=stdlib/editor
app=examples/browser/editor
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled" WVL_STDLIB="$PWD/stdlib"
for dir in "$d" "$app" "$lib"; do "$wvl" format --check "$dir"; done
spec="$d/edit.py.lawspec"
"$wvl" spec fmt --check "$spec"
"$wvl" spec check "$spec"
"$wvl" spec generate "$spec" --target wavelet -o "$work/model.rs.wvl"
text=(stdlib/text/{parts,replace,list,search}.rs.wvl)
test_laws() {
    local args=() source
    for source in "$d/bindings.rs.wvl" "$1" "${text[@]}"; do
        args+=(--bindings "$source")
    done
    "$wvl" spec test "$spec" "${args[@]}" --count 512 --seed 42 --target "$2"
}
source="$lib/editor.rs.wvl"
test_laws "$source" js
test_laws "$source" browser
first='a + Block_da(block)'
last='b + Block_db(block)'
sed "s/$first, $last/$last, $first/" "$source" >"$work/swapped.rs.wvl"
if test_laws "$work/swapped.rs.wvl" js >"$work/log" 2>&1; then
    echo 'Swapping the two ends of a selection passed' >&2
    exit 1
fi
grep -F 'failed law Indent preserves backward selection' "$work/log"
"$wvl" run "$lib/editor_bridge.rs.wvl" >"$work/selection.mjs"
"$wvl" page LessonEditor "$app/demo.rs.wvl" \
    "$lib"/{editor,editor_dom,editor_host}.rs.wvl "${text[@]}" \
    --dependency "wavelet-textarea=$work/selection.mjs" -o "$work/lesson.html"
node "$d/browser.cjs" "$work/lesson.html"
