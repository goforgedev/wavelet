#!/usr/bin/env bash
set -euo pipefail
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
cd "$dir"
cat >answer.wvl <<'WVL'
-- Both files use the same parameter groups as a basic LawSpec function.
function add (x of type Int) (y of type Int) -> Int is
  x + y
end function

function main() -> Int is
  add(20, 22)
end function
WVL
test "$("$1" run answer.wvl)" = 42
"$1" convert --from canonical --to law
test "$("$1" run wavelet-law/answer.law.wvl)" = 42
"$1" convert wavelet-law --to canonical
test "$("$1" run wavelet-canonical/answer.wvl)" = 42

printf '// A legacy function\nfn main()->Int{42}\n' >old.wvl
test "$("$1" run old.wvl)" = 42
grep -Fq '// A legacy function' old.wvl
"$1" convert old.wvl --to canonical -o migrated
grep -Fq 'function main' migrated/old.wvl
test "$("$1" run migrated/old.wvl)" = 42
