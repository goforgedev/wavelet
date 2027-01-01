#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$work/disabled"
export GOWORK=off GOPROXY=off GOTOOLCHAIN=local
d=tests/library/encoding
"$wvl" format --check "$d/gzip.rs.wvl"
"$wvl" build --target js --entry PackageReader.main \
    stdlib/encoding/{byte_view,archive,tar,json_stream,json_format}.rs.wvl stdlib/text/strconv.rs.wvl stdlib/io/{read,grant_read}.rs.wvl \
    "$d/gzip.rs.wvl" -o "$work/decode.cjs"
go build -o "$work/inspect" "$d/gzip/check.go"
source_dir=$PWD/tools/npm/lawspec
if [[ -n ${WVL_LIBRARY_LAWSPEC_TGZ:-} ]]; then
    cp "$WVL_LIBRARY_LAWSPEC_TGZ" "$work/published.tgz"
fi
cd "$work"
./inspect make "$source_dir"
decode() {
    local name=$1 expected=$2
    printf '{"version":1,"readers":{"package":"%s.tgz"},"writers":{"tar":"%s.tar"}}\n' \
        "$name" "$name" >package.json.grants
    local result
    result=$(node decode.cjs --grants package.json.grants --audit-grants 2>audit)
    node -e 'const a=JSON.parse(require("node:fs").readFileSync("audit","utf8"))
        const n=process.argv[1].startsWith("saved")?2:1
        if(a.opened!==n || a.closed!==n || a.active || a.automatic || a.writes!==n-1) process.exit(1)' "$result"
    if [[ "$expected" == saved ]]; then
        local manifest
        manifest=$(./inspect "$name.tgz" "$name.tar")
        [[ "$result" == "$manifest" ]]
        echo "Checked the USTAR listing and both JSON formats of $name.tgz"
    else
        [[ "$result" != saved && -n "$result" && ! -e "$name.tar" ]]
        if [[ "$expected" != any ]]; then [[ "$result" == "$expected" ]]; fi
        echo "Refused $name.tgz ($result)"
    fi
}
decode local saved
decode truncated any
decode double 'invalid gzip payload'
decode damaged 'gzip CRC mismatch'
decode limit 'gzip output exceeds byte budget'
decode long 'input too long'
decode linked 'invalid or unsupported USTAR header'
decode broken 'invalid package JSON'
if [[ -n ${WVL_LIBRARY_LAWSPEC_TGZ:-} ]]; then
    shasum -a 256 -c - <<'SUM'
49c0005fc7a01107180b4d3c0eb2fd005a9ad25f0c816977c6e611beed0b7f62  published.tgz
SUM
    decode published saved
fi
