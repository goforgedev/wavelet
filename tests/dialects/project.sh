#!/usr/bin/env bash
set -euo pipefail
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
"$1" convert examples/cloud/infra.rs.wvl --to canonical -o "$dir/demo"
"$1" up --local "$dir/demo" --check
"$1" convert "$dir/demo" --to java -o "$dir/java"
"$1" up --local "$dir/java" --check
python3 -B tests/dialects/project.py "$1"
