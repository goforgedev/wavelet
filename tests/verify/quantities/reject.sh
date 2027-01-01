#!/usr/bin/env bash
# Runs from check.sh's temporary oracle workspace. Use a separate output
# directory per negative to rule out stale successful compilations.
set -euo pipefail
bad() {
    mkdir "$1"
    sed "$2" Main.idr >"$1/Main.idr"
    if (cd "$1" && idris2 --check Main.idr) >log 2>&1; then
        echo "accepted invalid Idris control $1" >&2
        exit 1
    fi
    grep -Fq "$3" log || { cat log; exit 1; }
    test ! -d "$1/build/exec"
}
bad erased 's/insertBit _ xs False _ = xs/insertBit n xs False _ = case n of { Z => xs; S k => xs }/' \
    'n is not accessible'
bad duplicate 's/close (Total x) = x/close x = close x + close x/' 'linear name x'
bad omitted 's/close (Total x) = x/close x = 0/' '0 uses of linear name x'
bad partial '/^insertBit _ xs False/d' 'insertBit is not covering'
bad recurse 's/let rest = samples k/let rest = samples (S k)/' 'not total'
echo 'Idris rejects erased runtime access, linear misuse and partial recursion'
