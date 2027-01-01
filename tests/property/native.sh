#!/usr/bin/env bash
# These profiles execute the supplied implementation within the test process.
set -euo pipefail
wvl=$(command -v "${1:?pass the compiler executable}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
export WVL_STDLIB=$PWD/stdlib
for suite in java/native go/native ts/native js/native clr/direct direct; do
    bash "tests/property/$suite/check.sh" "$wvl"
done
bash tests/property/direct/layout.sh "$wvl"
for engine in java go; do
    bash "tests/property/$engine/native/structured.sh" "$wvl"
done
bash tests/property/clr/direct/structured.sh "$wvl"
