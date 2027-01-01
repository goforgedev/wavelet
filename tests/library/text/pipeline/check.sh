#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_STDLIB=$PWD/stdlib WVL_REFERENCE="$work/disabled"
export GOWORK=off GOPROXY=off GOTOOLCHAIN=local
d=tests/library/text/pipeline
"$wvl" format --check "$d/pipeline.rs.wvl"
"$wvl" web ListPipeline stdlib/text/{search,replace,parts,list,case_data,case,list_case,order}.rs.wvl \
    "$d/pipeline.rs.wvl" -o "$work/pipeline.mjs"
go run "$d/input.go" "${WVL_LIBRARY_PIPELINE_SIZE:-4096}" | \
    node --stack-size=256 --max-old-space-size=512 "$d/check.mjs" "$work/pipeline.mjs"
