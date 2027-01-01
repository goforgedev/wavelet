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
