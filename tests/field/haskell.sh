#!/usr/bin/env bash
set -euo pipefail
here=$(dirname "$0")
python3 -B "$here/models.py" "$1" haskell
bash "$here/frameworks.sh" "$1" haskell
