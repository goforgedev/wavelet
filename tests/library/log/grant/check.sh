#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled" WVL_STDLIB="$PWD/stdlib"
export GOWORK=off GOPROXY=off GOTOOLCHAIN=local
d=tests/library/log/grant
if [[ -n ${2:-} ]]; then
    replies=$2
    typed=${3:-$(dirname "$2")/typed.ndjson}
else
    bash tests/library/net/routes/check.sh "$wvl" "$work"
    replies=$work/router-live/replies.ndjson
    typed=$work/router-live/typed.ndjson
fi
"$wvl" format --check stdlib/log/{record,grant}.rs.wvl "$d/audit.rs.wvl"
build=("$wvl" build --target js --entry RouteAudit.main
    stdlib/text/{search,replace,parts,list,order,strconv}.rs.wvl
    stdlib/time/{calendar,rfc3339}.rs.wvl
    stdlib/encoding/{byte_view,json_stream,json_object,json_format,json_lines,json_write,json_marshal}.rs.wvl
    stdlib/net/{problem,problem_read}.rs.wvl
    stdlib/io/{bufio,lines}.rs.wvl stdlib/log/record.rs.wvl)
"${build[@]}" stdlib/log/grant.rs.wvl "$d/audit.rs.wvl" -o "$work/audit.cjs"
go build -o "$work/check" "$d/check.go"
"$work/check" "$work/audit.cjs" "$replies" "$typed"

cmp "$work/normal/events" "$work/typed/events"
mkdir "$work/broken"
sed 's/if byte_len(raw) > Delivery_remaining(d)/if false/' \
    stdlib/log/grant.rs.wvl >"$work/broken/grant.rs.wvl"
"${build[@]}" "$work/broken/grant.rs.wvl" "$d/audit.rs.wvl" -o "$work/broken/audit.cjs"
if "$work/check" "$work/broken/audit.cjs" "$replies" "$typed" >"$work/log" 2>&1; then
    echo 'The total delivery budget was ignored' >&2
    exit 1
fi
grep -Fq 'shortBudget unexpected delivery' "$work/log" || {
    cat "$work/log" >&2
    exit 1
}

for action in 'close_writer(w)' 'revoke_writer(w)'; do
    sed "s/let d = audit/let retired = $action; let d = audit/" \
        "$d/audit.rs.wvl" >"$work/inactive.rs.wvl"
    if "${build[@]}" stdlib/log/grant.rs.wvl "$work/inactive.rs.wvl" \
        -o "$work/invalid.cjs" >"$work/fail" 2>&1; then
        echo "accepted $action before logging" >&2
        exit 1
    fi
    grep -q 'closed or revoked' "$work/fail" || { cat "$work/fail" >&2; exit 1; }
    test ! -e "$work/invalid.cjs"
done

cd "$work"
echo '{"version":1,"readers":{"replies":"normal/raw"}}' >denied
echo '{"version":1,"readers":{"replies":"normal/raw"},"writers":{"log":"existing"}}' >occupied
echo KEEP >existing
refuse() {
    if node audit.cjs --grants "$1" --audit-grants >stdout 2>stderr; then
        echo "Expected refusal of $1" >&2
        exit 1
    fi
    grep -Fq "$2" stderr || { cat stderr >&2; exit 1; }
    tail -1 stderr | node -e 'const a=JSON.parse(require("node:fs").readFileSync(0,"utf8"))
        if(a.active || a.writes || a.reads || a.opened!==1 || a.closed!==1 || a.automatic!==1) process.exit(1)'
}
refuse denied 'permission denied for writers grant log'
refuse occupied 'EEXIST'
test "$(cat existing)" = KEEP
echo 'Inactive log grants rejected and occupied output preserved'
