#!/usr/bin/env bash
set -euo pipefail
: "${WVL_PLAYWRIGHT:?Set WVL_PLAYWRIGHT to a Playwright module directory}"
exec python3 -B "$(dirname "$0")/package.py" "$1"
