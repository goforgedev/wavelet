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
    stdlib/text/{search,replace,parts,list,order,strconv}.rs.wvl stdlib/encoding/csv.rs.wvl \
    stdlib/io/{bufio,lines,read,grant_read}.rs.wvl "$sourceFile" \
    -o "$work/packages.cjs"
go list std >"$work/raw"
cp docs/beta13/go-references.tsv "$work/references"
cd "$work"
cat >grants.json <<'JSON'
{"version":1,"readers":{"packages":"raw","references":"references"},"writers":{"ledger":"output"}}
JSON
generate_ledger() {
    local issue
    issue=$(node packages.cjs --grants grants.json) || return 1
    if [[ -n $issue ]]; then
        printf '%s\n' "$issue" >&2
        return 1
    fi
    mv output "$1"
}
generate_ledger packages.txt
if [[ ${2:-} == --check ]]; then
    grep -Ev '(^|/)(internal|vendor)(/|$)' raw | sort >expected
    cmp expected packages.txt
    # Exercise unsorted input, duplicate paths and non-public subtrees.
    printf '%s\n' strings archive/tar strings a/vendor x/internal/foo >>raw
    generate_ledger mixed
    cmp expected mixed
    # Force arbitrary short reads and splits between CR and LF.
    sed 's/"version":1/"version":1,"maxTransfer":1/' grants.json >one.json
    mv grants.json normal.json
    mv one.json grants.json
    cp raw valid-input
    awk '{printf "%s\r\n",$0}' valid-input >raw
    generate_ledger partial
    cmp expected partial
    mv normal.json grants.json
    for bad in 'two packages' long; do
        cp valid-input raw
        if [[ $bad == long ]]; then
            printf '%04096d\n' 0 >>raw
            message='line too long'
        else
            printf '%s\n' "$bad" >>raw
            message='invalid package path'
        fi
        if generate_ledger rejected 2>error; then
            echo 'Invalid package input accepted' >&2
            exit 1
        fi
        grep -Fq "$message" error || { cat error >&2; exit 1; }
        test ! -e output && test ! -e rejected
    done
    mv valid-input raw
    # Include quoted tabs, embedded newlines and a quoted path.
    printf '"strings"\t"Name\there"\t"first\r\nsecond"\r\n' >>references
    generate_ledger quoted
    cmp expected quoted
    cp references valid
    check_rejection() {
        cp valid references
        printf '%b\n' "$1" >>references
        if generate_ledger rejected 2>error; then
            echo 'Invalid package reference accepted' >&2
            exit 1
        fi
        grep -Fq "$2" error || { cat error >&2; exit 1; }
        test ! -e output && test ! -e rejected
    }
    check_rejection "$(printf '%065537d' 0)" "go-references.tsv input too long"
    line=$(( $(wc -l <valid) + 1 ))
    check_rejection 'nonexistent/wavelet\tMissing\tMissing' "tsv:$line:1 unknown public package"
    check_rejection 'strings\tμ🐢\t' "tsv:$line:16 missing scope"
    check_rejection 'strings\t\tScope' "tsv:$line:9 missing modules"
    check_rejection 'strings\tshort' 'field count'
    check_rejection 'strings\tx\t"bad' 'quote'
fi
cat packages.txt
