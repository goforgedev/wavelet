#!/usr/bin/env bash
set -euo pipefail
python3 -B tests/dialects/pairs.py "$1"
