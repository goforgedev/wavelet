#!/usr/bin/env bash
# A sequential block has one value, with all earlier locals in scope.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl;; esac
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled"
cd "$work"
cat >old <<'WVL'
function main() -> Int is
  let first = 20 in
    let second = first + 1 in
      second * 2
    end let
  end let
end function
WVL
cat >preferred <<'WVL'
function main() -> Int is
  let
    first = 20
    second = first + 1
  in
    second * 2
  end let
end function
WVL
for suffix in .law.wvl .wvl; do
    file=answer$suffix
    cp old "$file"
    "$wvl" format "$file"
    cmp preferred "$file"
    "$wvl" format --check "$file"
    test "$("$wvl" run "$file")" = 42
    sed 's/first/in/g' old >"$file"
    test "$("$wvl" run "$file")" = 42
    "$wvl" format --check "$file"
    sed -e 's/second =/first =/' -e 's/second \*/first */' preferred >"$file"
    if "$wvl" run "$file" >log 2>&1; then exit 1; fi
    grep -q 'shadowed' log
    sed 's/first = 20/first = second/' preferred >"$file"
    if "$wvl" run "$file" >log 2>&1; then exit 1; fi
    grep -q 'unknown' log
done

mkdir source
cat >source/start.wvl <<'WVL'
module Answers
import Number (twice)
export main
function main() -> Int is
  definition:
    let
      -- The words in this comment are inert: in let end let.
      first = 20
      nextValue = if first = 20 then first + 1 else 0 end if
    in
      let
        resultValue = twice(nextValue)
        accepted = resultValue = 42
      in
        if accepted then resultValue else 0 end if
      end let
    end let
  end definition
end function
WVL
cat >source/number.law.wvl <<'WVL'
module Number
export twice
function twice(n of type Int) -> Int is
  let sum = n + n in
    -- Retain the old comment boundary and the declaration names.
    let law = sum in
      (law + 0)
    end let
  end let
end function
WVL
test "$("$wvl" run source/*.wvl)" = 42
"$wvl" format --check source
grep -q 'Retain the old comment boundary' source/number.law.wvl
grep -q 'in let end let' source/start.wvl
cat >wavelet.wvl <<'WVL'
module ProjectFile
import Project (Project, Targets, Sources, source, test, build, manifest)
export main
function main() -> Text is
  let
    files = source("source/*.wvl")
    tests = build(test("grouped", "Answers.main", files, "42"))
  in
    manifest(Project("", "", tests))
  end let
end function
WVL
test "$("$wvl" project . grouped)" = 42
for d in canonical law; do
    "$wvl" convert source --to "$d" -o "$d"
    file=$(find "$d" -name 'start*.wvl')
    test "$(grep -c '^  let$' "$file")" = 1
    test "$(grep -c '^  in$' "$file")" = 1
    test "$(grep -c '^  end let$' "$file")" = 1
    grep -q '^    first = 20$' "$file"
    grep -q '^    nextValue = ' "$file"
    grep -q '^    accepted = ' "$file"
    test "$("$wvl" run "$d"/*.wvl)" = 42
    "$wvl" convert "$d" --to rs -o "back-$d"
done
diff -ru back-canonical back-law
for body in 'let\nin\n42\nend let' 'let\nx = 1 y = 2\nin\ny\nend let' \
            'let\nx = 21\ny = 2\nx * y\nend let' 'let\nx = 1\nin\nx' \
            'let\nx = 1\ny =\nin\ny\nend let'; do
    printf 'function main() -> Int is\n%b\nend function\n' "$body" >bad.wvl
    if "$wvl" convert bad.wvl --to rs -o bad >log 2>&1; then exit 1; fi
    grep -q 'bad.wvl' log
    test ! -e bad
done
echo 'Structured let blocks, mixed scopes, migration and invalid bindings passed'
