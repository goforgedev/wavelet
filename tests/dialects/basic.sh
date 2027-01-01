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
