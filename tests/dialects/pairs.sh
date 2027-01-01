#!/usr/bin/env bash
set -euo pipefail
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
for form in canonical rs py ml ex logo lisp law java; do
    "$1" convert examples/armboot --to "$form" -o "$dir/$form"
    "$1" spec convert examples/lawspec/views/canonical --to "$form" -o "$dir/$form-spec"
done
