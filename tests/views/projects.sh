#!/usr/bin/env bash
# Run the converted tree itself, without converting its manifest back.
set -euo pipefail
v=$(command -v "${1:-wvl}")
case "$v" in /*) ;; *) v=$PWD/$v;; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB=$PWD/stdlib WVL_REFERENCE=$tmp/disabled
mkdir -p "$tmp/src/ui"
cp examples/browser/mount.rs.wvl "$tmp/src/ui/"
cp tests/lawspec/units/counter.rs.wvl "$tmp/src/"
cat > "$tmp/src/wavelet.rs.wvl" <<'WVL'
module ProjectFile
import Project (Project, Targets, Sources, source, page, specTest, build, manifest)
export main

fn main() -> Text {
    let pages = build(page("demo", "CounterApp", source("ui/*.rs.wvl")));
    let check = specTest(
        "contract", "counter.lawspec", "js", source("counter.rs.wvl")
    );
    manifest(Project("", "", Targets_push(pages, check)))
}
WVL
"$v" format "$tmp/src"
for d in rs py ml ex lisp logo law; do
    "$v" convert "$tmp/src" --to "$d" -o "$tmp/$d"
    cp tests/lawspec/units/counter.lawspec "$tmp/$d/"
    "$v" project "$tmp/$d" --list > "$tmp/$d.list"
    cmp "$tmp/rs.list" "$tmp/$d.list"
    "$v" project "$tmp/$d" contract > "$tmp/$d.result"
    cmp "$tmp/rs.result" "$tmp/$d.result"
    grep -q '3 laws' "$tmp/$d.result"
    "$v" project "$tmp/$d" demo --out "$tmp/site-$d"
    cmp "$tmp/site-rs/demo.html" "$tmp/site-$d/demo.html"
    "$v" format --check "$tmp/$d"
done
"$v" test-page "$tmp/site-logo/demo.html" --offline --expect 'Count · 0'
"$v" spec test "$tmp/py/counter.lawspec" --bindings "$tmp/ml/counter.ml.wvl" \
    --target browser --count 64
"$v" spec hegel "$tmp/py/counter.lawspec" --bindings "$tmp/ex/counter.ex.wvl" \
    -o "$tmp/hegel"
test -s "$tmp/hegel/model.mjs"
# An explicit match wins even if a same-stem converted view exists.
cp "$tmp/src/counter.rs.wvl" "$tmp/py/"
printf 'broken\n' > "$tmp/py/counter.py.wvl"
"$v" project "$tmp/py" contract > "$tmp/mixed"
cmp "$tmp/rs.result" "$tmp/mixed"
reject() {
    local reason=$1
    shift
    if "$v" "$@" > "$tmp/err" 2>&1; then exit 1; fi
    grep -F "$reason" "$tmp/err"
}
cp "$tmp/src/wavelet.rs.wvl" "$tmp/py/"
reject 'expected one wavelet.FORM.wvl' project "$tmp/py" --list
"$v" project "$tmp/py/wavelet.py.wvl" --list > "$tmp/explicit"
cmp "$tmp/py.list" "$tmp/explicit"
rm "$tmp/law/counter.law.wvl"
reject 'empty source pattern' project "$tmp/law" contract
reject 'distinct source file' spec test "$tmp/py/counter.lawspec" \
    --bindings "$tmp/py/counter.no.wvl"
echo 'Converted manifests, pages, typed bindings and refusal cases passed'
