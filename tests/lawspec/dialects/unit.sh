#!/bin/sh
set -eu
root=$(CDPATH='' cd -- "$(dirname -- "$0")/../../.." && pwd)
wvl=${1:-wvl}
cd "$root"
export WVL_STDLIB="$root/stdlib" WVL_REFERENCE="$root/.disabled"
"$wvl" exec ProjectionCheck.main \
  tests/lawspec/dialects/projection.rs.wvl \
  stdlib/lawspec/reader.rs.wvl stdlib/lawspec/legacy.rs.wvl stdlib/lawspec/format.rs.wvl \
  stdlib/lawspec/dialects.rs.wvl \
  stdlib/parsing/grammar.rs.wvl stdlib/parsing/grammar_source.rs.wvl \
  stdlib/compiler/bytes.rs.wvl stdlib/compiler/tokens.rs.wvl | grep -x 42
