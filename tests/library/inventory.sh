#!/usr/bin/env bash
# Regenerate in a fresh directory. Only the two pinned metadata files
# use the network. The conformance tests themselves run offline.
set -euo pipefail
out=${1:?provide a new output directory}
mkdir "$out"
cd "$out"
export LC_ALL=C GOPROXY=off GOWORK=off GOTOOLCHAIN=local
go version
go list std | grep -Ev '(^|/)(internal|vendor)(/|$)' | sort >go-stdlib.txt
repo=https://raw.githubusercontent.com/goplus
revision=80e3d6a1446e7d7715b4aa66e08684463747df8b
curl -fsSL "$repo/xgo/$revision/cl/builtin.go" -o xgo
curl -fsSL "$repo/gogen/v1.26.7/builtin.go" -o gogen
shasum -a 256 -c - <<'SUMS'
ed9c9085c2a55cb6923f678dcf5747613feb83f7db140e469d7c7480e2455d0f  gogen
69de38d555db9fa6d3d0e825b8654e803ecdfc0c3cb3750479673ae388055803  xgo
SUMS
{
    printf 'receiver\tmethod\tsource\n'
    awk -F'"' '/stringTI = / { receiver="string" }
        /stringSliceTI = / { receiver="[]string" }
        /tis := / { receiver="" }
        receiver && /\{"/ { print receiver "\t" $2 "\tgogen" }' gogen
    awk -F'"' '/ti := pkg.BuiltinTI/ {
            receiver = /NewSlice/ ? "[]string" : "string"
        }
        /BuiltinMethod\{Name:/ { print receiver "\t" $2 "\txgo" }' xgo
} >xgo-methods.tsv
grep -q 'LastIndexByte' xgo-methods.tsv
