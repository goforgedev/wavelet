#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$work/disabled"
export GOWORK=off GOPROXY=off GOTOOLCHAIN=local
d=tests/library/path/glob
"$wvl" format --check stdlib/path/grant_glob.rs.wvl "$d/tree.rs.wvl"
build=("$wvl" build --target js --entry GlobTree.main stdlib/text/search.rs.wvl
    stdlib/path/{match,glob,grant_glob}.rs.wvl stdlib/encoding/json_write.rs.wvl)
"${build[@]}" "$d/tree.rs.wvl" -o "$work/tree.cjs"
sed -e '/let closed = revoke_directory/d' \
    -e 's/let out = scan/let gone = revoke_directory(d); let out = scan/' \
    "$d/tree.rs.wvl" >"$work/inactive.rs.wvl"
if "${build[@]}" "$work/inactive.rs.wvl" -o "$work/bad.cjs" >"$work/refusal" 2>&1; then
    echo 'Accepted revoked directory' >&2
    exit 1
fi
grep -q 'closed or revoked' "$work/refusal" || { cat "$work/refusal" >&2; exit 1; }
test ! -e "$work/bad.cjs"
go build -o "$work/inspect" "$d/check.go"
cp -R compiler stdlib "$work/"
cd "$work"
./inspect
deny() {
    printf '%s\n' "$1" >policy
    if node tree.cjs --grants policy --audit-grants >out 2>diagnostic; then
        echo "Missing directory refusal for $2" >&2
        exit 1
    fi
    grep -Fq "$2" diagnostic || { cat diagnostic >&2; exit 1; }
    test ! -s out
    tail -1 diagnostic | node -e 'const a=JSON.parse(require("node:fs").readFileSync(0,"utf8"))
        if(a.opened || a.active || a.reads || a.writes) process.exit(1)'
}
deny '{"version":1}' 'permission denied for directories grant tree'
deny '{"version":1,"directories":{"tree":"missing"}}' 'ENOENT'
ln -s ../stdlib fixture/link
deny '{"version":1,"directories":{"tree":"fixture"}}' 'only regular, unlinked source files are granted'
echo 'Missing, denied, revoked and symlink-bearing trees refused'
