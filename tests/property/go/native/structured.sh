#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:?compiler}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
d=$(cd "$(dirname "$0")/../../direct" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
unset WVL_COUNT WVL_CASE WVL_REPLAY WVL_SEED WVL_LAW
export WVL_REFERENCE="$tmp/missing" GOWORK=off
cp "$d"/{list,point,bounds}.lawspec .
cat >impl.go <<'GO'
package main
type Point struct {x, y int32}
type Box struct {first, last Point; depth int32}
func left(b Box) int32 { return b.first.x }
func first(p Point) int32 { return p.x }
func size(xs []int32) int32 {
	if len(xs) > 0 { xs[0] = 633 }
	return int32(len(xs))
}
GO
compile() { go test -mod=readonly -c -o check .; }
run() {
    local status=0
    PATH=/nonexistent WVL_LAW=lawCase1 WVL_CHECK=/missing \
        ./check -test.v >report 2>&1 || status=$?
    if [[ $status != "$1" ]] || ! grep -F "$2" report; then
        cat report >&2
        exit 1
    fi
}
for domain in list point bounds; do
    "$wvl" spec hegel "$domain.lawspec" --target go \
        --bindings impl.go --seed 42 --count 128 -o "$domain"
    test ! -e "$domain/model.mjs"
    test ! -e "$domain/check.mjs"
    cd "$domain"
    compile
    run 0 'passed=128'
    if [[ $domain == point ]]; then
        sed 's/return p.x/return p.y/' ../impl.go >bindings.go
        example='[[0,1]]'
    elif [[ $domain == bounds ]]; then
        sed 's/b.first.x/b.last.x/' ../impl.go >bindings.go
        example='[[0,0,1,0,0]]'
    else
        sed 's/return int32(len(xs))/if len(xs) >= 2 { return 0 }; return int32(len(xs))/' \
            ../impl.go >bindings.go
        example='[[0,0]]'
    fi
    compile
    run 1 "falsified lawCase1 WVL_REPLAY=$example"
    WVL_REPLAY="$example" WVL_SEED=7331 run 1 "falsified lawCase1 WVL_REPLAY=$example"
    for invalid in '[[1,true]]' '[[0,null]]' '[null]' '[[0, 1]]' '[[0,2147483648]]'; do
        WVL_REPLAY="$invalid" run 1 'invalid Int32 array'
    done
    if [[ $domain != list ]]; then
        WVL_REPLAY='[[0]]' run 1 'invalid Int32 array'
        sed 's/x, y int32/y, x int32/' ../impl.go >bindings.go
        if compile >report 2>&1; then exit 1; fi
        grep -F 'cannot convert' report
    else
        WVL_REPLAY='[[]]' run 1 'failure did not reproduce'
    fi
    cd ..
done
sed 's/List Int32/List UInt32/g' list.lawspec >invalid.lawspec
if "$wvl" spec hegel invalid.lawspec --target go --bindings impl.go -o refuse; then
    exit 1
fi
test ! -e refuse
echo 'Direct Go list and record draws, shrinking, typed replay and shape errors passed'
