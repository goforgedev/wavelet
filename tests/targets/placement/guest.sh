#!/usr/bin/env bash
set -euo pipefail
WVL_PLACEMENT_CONTAINER=1 bash "$(dirname "$0")/check.sh" "$1"
