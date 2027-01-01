#!/usr/bin/env bash
# Build the ledger from the current Go toolchain in a fresh directory.
set -euo pipefail
wvl=$(command -v "${1:-${WVL:-wvl}}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$work/disabled"
export GOWORK=off GOPROXY=off GOTOOLCHAIN=local LC_ALL=C
sourceFile=tests/library/generate/packages.rs.wvl
"$wvl" format --check "$sourceFile"
"$wvl" build --target js --entry StandardPackages.main \
    stdlib/text/{search,replace,parts,list,order}.rs.wvl stdlib/encoding/csv.rs.wvl "$sourceFile" \
    -o "$work/packages.cjs"
go list std >"$work/raw"
cp docs/beta13/go-references.tsv "$work/references"
cd "$work"
cat >grants.json <<'JSON'
{"version":1,"readers":{"packages":"raw","references":"references"}}
JSON
node packages.cjs --grants grants.json >packages.txt
if [[ ${2:-} == --check ]]; then
    grep -Ev '(^|/)(internal|vendor)(/|$)' raw | sort >expected
    cmp expected packages.txt
    # Exercise unsorted input, duplicate paths and non-public subtrees.
    printf '%s\n' strings archive/tar strings a/vendor x/internal/foo >>raw
    node packages.cjs --grants grants.json >mixed
    cmp expected mixed
    # Include quoted tabs, embedded newlines and a quoted path.
    printf '"strings"\t"Name\there"\t"first\r\nsecond"\r\n' >>references
    node packages.cjs --grants grants.json >quoted
    cmp expected quoted
    cp references valid
    # Refuse a missing package, malformed width and unclosed quote.
    for row in 'nonexistent/wavelet\tMissing\tMissing' 'strings\tshort' 'strings\tx\t"bad'; do
        cp valid references
        printf '%b\n' "$row" >>references
        if node packages.cjs --grants grants.json >rejected 2>error; then
            echo 'Invalid package reference accepted' >&2
            exit 1
        fi
        grep -q 'requires failed' error || { cat error >&2; exit 1; }
        test ! -s rejected
    done
fi
cat packages.txt
