#!/usr/bin/env bash
# Regenerate in a fresh directory. Only the two pinned metadata files
# use the network. The conformance tests themselves run offline.
set -euo pipefail
out=${1:?provide a new output directory}
mkdir "$out"
export LC_ALL=C GOPROXY=off GOWORK=off GOTOOLCHAIN=local
go version
bash "$(dirname "$0")/generate/packages.sh" "${2:-${WVL:-wvl}}" >"$out/go-stdlib.txt"
cd "$out"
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

# Keep non-string declarations separate from the string coverage table.
# This is the pinned XGo registry and GoGen method set, not Go's universe.
{
    printf 'kind\treceiver\tname\tsource\n'
    awk -F'"' '
        /osxTI = / { receiver="os.File" }
        /float64TI = / { receiver="float64" }
        /intTI = / { receiver="int" }
        /int64TI = / { receiver="int64" }
        /uint64TI = / { receiver="uint64" }
        /stringTI = / { receiver="" }
        /typ: tySlice,/ { receiver="[]T" }
        /typ: tyChan,/ { receiver="chan T" }
        /for _, ti := range tis/ { receiver="" }
        receiver && /\{"/ { print "method\t" receiver "\t" $2 "\tgogen" }
    ' gogen
    awk -F'"' '
        /typs := \[\]string/ {
            for (i=2; i<=NF; i+=2) print "type\t-\t" $i "\txgo"
        }
        /NewTypeName\(token.NoPos, builtin, "/ {
            print "type\t-\t" $2 "\txgo"
        }
        /NewOverloadFunc\(token.NoPos, builtin, "/ {
            print "function\t-\t" $2 "\txgo"
        }
        /initBuiltinFns\(builtin, scope,/ { listed=1 }
        listed {
            for (i=2; i<=NF; i+=2) print "function\t-\t" $i "\txgo"
        }
        /\}\)/ { listed=0 }
    ' xgo
} >xgo-other.tsv
test "$(wc -l <xgo-other.tsv)" -eq 34
