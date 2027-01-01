#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$work/disabled"
export GOWORK=off GOPROXY=off GOTOOLCHAIN=local
d=tests/library/encoding/json_decoder
if [[ -n ${2:-} ]]; then
    source_dir=$2
else
    bash tests/library/net/routes/check.sh "$wvl" "$work"
    source_dir=$work/router-live
fi
"$wvl" format --check stdlib/encoding/grant_json.rs.wvl "$d/read.rs.wvl"
build=("$wvl" build --target js --entry ReplyRecords.main
    stdlib/encoding/{byte_view,json_stream,json_decoder,json_format}.rs.wvl
    stdlib/text/strconv.rs.wvl)
"${build[@]}" stdlib/encoding/grant_json.rs.wvl "$d/read.rs.wvl" -o "$work/read.cjs"
go build -o "$work/check" "$d/check.go"
"$work/check" "$work/read.cjs" "$work" "$source_dir"
cmp "$source_dir/replies.ndjson" "$work/verified.ndjson"
cmp "$source_dir/typed.ndjson" "$work/verified-typed.ndjson"
if [[ -n ${3:-} ]]; then
    [[ ! -e "$3" ]]
    cp "$work/verified.ndjson" "$3"
fi
if [[ -n ${4:-} ]]; then
    [[ ! -e "$4" ]]
    cp "$work/verified-typed.ndjson" "$4"
fi
# Lose all unread bytes after the first complete record.
mkdir "$work/broken"
sed 's/window(v, n, View_length(v) - n)/window(v, n, 0)/' \
    stdlib/encoding/grant_json.rs.wvl >"$work/broken/grant_json.rs.wvl"
"${build[@]}" "$work/broken/grant_json.rs.wvl" "$d/read.rs.wvl" -o "$work/broken/read.cjs"
if "$work/check" "$work/broken/read.cjs" "$work/broken" "$source_dir" >"$work/mutation" 2>&1; then
    echo 'Lost read-ahead passed' >&2
    exit 1
fi
grep -q 'reply sequence mismatch case-0-4096' "$work/mutation" || {
    head -c 500 "$work/mutation" >&2
    exit 1
}
for action in 'close_reader(r)' 'revoke_reader(r)' 'close_writer(w)' 'revoke_writer(w)'; do
    sed "s/let p = begin/let retired = $action; let p = begin/" \
        "$d/read.rs.wvl" >"$work/inactive.rs.wvl"
    if "${build[@]}" stdlib/encoding/grant_json.rs.wvl "$work/inactive.rs.wvl" \
        -o "$work/inactive.cjs" >"$work/rejected" 2>&1; then
        echo "Accepted $action before JSON input or delivery" >&2
        exit 1
    fi
    grep -q 'closed or revoked' "$work/rejected" || { cat "$work/rejected" >&2; exit 1; }
    test ! -e "$work/inactive.cjs"
done
echo 'Lost JSON read-ahead and four stale grant cases rejected'
