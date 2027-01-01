#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
export WVL_STDLIB=$PWD/stdlib WVL_REFERENCE=$PWD/.no-reference
# Downloads signed, version-pinned providers. No cloud account required.
python3 -B tests/cloud/check.py "$wvl" --providers
# The companion review step uses only mocked, plan-only provider tests.
python3 -B tests/cloud/scope.py "$wvl" --providers
