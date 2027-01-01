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
inputs=(stdlib/encoding/{byte_view,archive,fixed}.rs.wvl stdlib/compress/{zlib,gzip}.rs.wvl
        stdlib/io/{read,grant_read}.rs.wvl "$d/gzip/store.rs.wvl")
"$wvl" format --check "$d/gzip/store.rs.wvl"
for entry in main short; do
    "$wvl" build --target js --entry "PackageStore.$entry" "${inputs[@]}" -o "$work/$entry.cjs"
done
packageSources=(stdlib/encoding/{byte_view,archive,fixed,tar,tar_writer}.rs.wvl
        stdlib/compress/{zlib,gzip}.rs.wvl stdlib/io/{read,grant_read}.rs.wvl)
"$wvl" format --check "$d/gzip/package.rs.wvl"
for entry in main repack; do
    "$wvl" build --target js --entry "LawPackage.$entry" "${packageSources[@]}" \
        "$d/gzip/package.rs.wvl" -o "$work/build-$entry.cjs"
done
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
store() {
    local name=$1 mode=$2 expected=$3 result
    printf '{"version":1,"readers":{"source":"%s.tar"},"writers":{"member":"%s-%s.gz"}}\n' \
        "$name" "$name" "$mode" >store.json
    result=$(node "$mode.cjs" --grants store.json --audit-grants 2>audit)
    [[ "$result" == "$expected" ]]
    node -e 'const a=JSON.parse(require("node:fs").readFileSync("audit","utf8"))
        const n=process.argv[1]==="saved"?2:1
        if(a.opened!==n || a.closed!==n || a.active || a.automatic || a.writes!==n-1) process.exit(1)' "$result"
    if [[ "$expected" == saved ]]; then
        ./inspect stored "$name-$mode.gz" "$name.tar"
    else
        [[ ! -e "$name-$mode.gz" ]]
    fi
}
for name in local 0 1 65535 65536 131071; do
    store "$name" main saved
    store "$name" short refused
done
./inspect local-main.gz local.tar >/dev/null
store 131072 main 'input too long'
if [[ -n ${WVL_LIBRARY_LAWSPEC_TGZ:-} ]]; then
    store published main saved
    store published short refused
    ./inspect published-main.gz published.tar >/dev/null
fi
# Construct a new archive from explicit source grants. The equivalent
# Go USTAR writer used the same metadata, so compare every tar byte.
mkdir source
for name in LICENSE lawspec.cjs package.json README.md; do
    cp "$source_dir/$name" "source/$name"
done
printf 'ignore' >source/unlisted
assemble() {
    local target=$1 expected=$2 result
    printf '{"version":1,"directories":{"source":"source"},"writers":{"output":"%s"}}\n' \
        "$target" >build.json
    result=$(node build-main.cjs --grants build.json --audit-grants 2>audit)
    [[ "$result" == "$expected" ]]
    node -e 'const a=JSON.parse(require("node:fs").readFileSync("audit","utf8"))
        const n=process.argv[1]==="saved"?5:4
        if(a.opened!==n || a.closed!==n || a.active || a.automatic || a.writes!==n-4) process.exit(1)' "$result"
}
assemble built.tgz saved
assemble again.tgz saved
cmp built.tgz again.tgz
./inspect built.tgz local.tar >/dev/null
./inspect members built.tgz local.tar
head -c 32769 /dev/zero >source/README.md
assemble failed.tgz 'invalid or oversized USTAR input'
[[ ! -e failed.tgz ]]
repack() {
    local input=$1
    printf '{"version":1,"readers":{"archive":"%s.tar"},"writers":{"output":"%s-copy.tgz"}}\n' \
        "$input" "$input" >copy.json
    [[ $(node build-repack.cjs --grants copy.json --audit-grants 2>audit) == saved ]]
    node -e 'const a=JSON.parse(require("node:fs").readFileSync("audit","utf8"))
        if(a.opened!==2 || a.closed!==2 || a.active || a.automatic || a.writes!==1) process.exit(1)'
    ./inspect members "$input-copy.tgz" "$input.tar"
}
repack local
cmp built.tgz local-copy.tgz
if [[ -n ${WVL_LIBRARY_LAWSPEC_TGZ:-} ]]; then
    repack published
fi
