#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
tools=${LEAN4_BIN:-${ELAN_HOME:-$HOME/.elan}/toolchains/leanprover--lean4---v4.37.1/bin}
if [[ -d "$tools" ]]; then export PATH="$tools:$PATH"; fi
for bin in lean leanexport leanchecker nanoda_bin; do command -v "$bin" >/dev/null; done
export WVL_STDLIB="$PWD/stdlib"
python3 -B tests/verify/lean/check.py "$wvl"
