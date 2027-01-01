#!/usr/bin/env bash
set -euo pipefail
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
cd "$dir"
cat >answer.java.wvl <<'WVL'
// Test the Java syntax before selecting a backend.
static Int twice(Int x) { return x + x; }
static Int main() { var value = 21; return twice(value); }
WVL
test "$("$1" run answer.java.wvl)" = 42
"$1" convert --from java --to rs
test "$("$1" run wavelet-rs/answer.rs.wvl)" = 42
"$1" convert wavelet-rs --to java
test "$("$1" run wavelet-java/answer.java.wvl)" = 42

# Java syntax can target a non-Java runtime. Both malformed programs
# must fail before creating the destination, including in check mode.
test "$("$1" run --target wasm answer.java.wvl)" = 42
for text in 'static long main() { return 42 }' \
            'static long main() { return 42; return 0; }' \
            'static long main(long) { return 42; }'; do
    printf '%s\n' "$text" > invalid.java.wvl
    if "$1" convert invalid.java.wvl --to rs -o bad; then exit 1; fi
    if "$1" convert invalid.java.wvl --to rs -o bad --check; then exit 1; fi
    test ! -e bad
done
cat >select.java.wvl <<'WVL'
module Choice
export choose
static <T> T choose(boolean pick, T first, T last) {
    return if pick { first } else { last };
}
WVL
cat >use.wvl <<'WVL'
module Client
import Choice (choose)
export main
function main() -> Int is
  choose[Int](true, 42, 0)
end function
WVL
test "$("$1" run --entry Client.main use.wvl select.java.wvl)" = 42
"$1" format --check use.wvl select.java.wvl
