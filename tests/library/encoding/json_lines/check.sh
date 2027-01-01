#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$work/disabled"
export GOWORK=off GOPROXY=off GOTOOLCHAIN=local
d=tests/library/encoding/json_lines
"$wvl" format --check stdlib/encoding/json_lines.rs.wvl "$d/read.rs.wvl"
build=("$wvl" build --target js --entry ReadRows.main
    stdlib/encoding/{byte_view,json_stream,json_format,json_lines}.rs.wvl
    stdlib/io/{bufio,lines}.rs.wvl stdlib/text/strconv.rs.wvl)
"${build[@]}" "$d/read.rs.wvl" -o "$work/read.cjs"
if [[ -n ${2:-} ]]; then
    "$2" list_case >"$work/oracle.ndjson"
else
    go run tests/library/oracle/*.go list_case >"$work/oracle.ndjson"
fi
go run "$d/check.go" "$work/read.cjs" "$work/oracle.ndjson"
for action in 'close_reader(r)' 'revoke_reader(r)' 'close_writer(w)' 'revoke_writer(w)'; do
    sed "s/let result = copyLines/let retired = $action; let result = copyLines/" \
        "$d/read.rs.wvl" >"$work/inactive.rs.wvl"
    if "${build[@]}" "$work/inactive.rs.wvl" -o "$work/inactive.cjs" >"$work/rejected" 2>&1; then
        echo "Accepted $action before JSON Lines" >&2
        exit 1
    fi
    grep -q 'closed or revoked' "$work/rejected" || { cat "$work/rejected" >&2; exit 1; }
    test ! -e "$work/inactive.cjs"
done
cd "$work"
echo '{"version":1,"writers":{"output":"missing"}}' >denied
echo '{"version":1,"readers":{"input":"oracle.ndjson"},"writers":{"output":"occupied"}}' >existing
echo KEEP >occupied
refuse() {
    if node read.cjs --grants "$1" --audit-grants >stdout 2>stderr; then
        echo "Expected refusal of $1" >&2
        exit 1
    fi
    grep -q "$2" stderr || { cat stderr >&2; exit 1; }
    tail -1 stderr | node -e 'const a=JSON.parse(require("node:fs").readFileSync(0,"utf8"))
        const n=Number(process.argv[1])
        if(a.active || a.writes || a.reads || a.opened!==n || a.closed!==n || a.automatic!==n) process.exit(1)' "$3"
}
refuse denied 'permission denied for readers grant input' 0
test ! -e missing
refuse existing 'EEXIST' 1
test "$(cat occupied)" = KEEP
echo 'JSON Lines rejected inactive and denied grants and preserved the existing output'
