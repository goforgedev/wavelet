#!/usr/bin/env bash
set -euo pipefail
src=$1
web=$2
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export GOWORK=off GOTOOLCHAIN=local GOPROXY=off
mkdir -p "$work/xgo/ng"
cp "$src"/{big,int128,uint128}.go "$work/xgo/ng/"
(
    cd "$work/xgo/ng"
    shasum -a 256 -c - <<'CHECK' >&2
860ab917f5f4df43bfae4301467c051c403686d41607b666f4254626706edc07  big.go
8a949be83adef9e2b008212a437e893d428cae4478efff516d18f83e1b87c35f  int128.go
1f4f70e949583e72b3917669a30aeeeeb62788a910bcb9a2b4854ce9f3f3db24  uint128.go
CHECK
)
cp tests/library/oracle/*.go "$work"
cp tests/library/xgo/wide/check.go "$work/xgo_wide.go"
(
    cd "$work"
    printf 'module github.com/qiniu/x\n\ngo 1.25\n' >go.mod
    go build -o compare .
)
"$work/compare" xgo_wide | node tests/library/compare.mjs "$web" WideArithmetic
