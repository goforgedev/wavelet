#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$work/disabled"
export GOWORK=off GOPROXY=off GOTOOLCHAIN=local
d=tests/targets/go
"$wvl" format --check "$d"/{imports_bindings,library}.rs.wvl \
    "$d"/invalid/*.rs.wvl stdlib/go/*.rs.wvl
"$wvl" spec fmt --check "$d/imports.lawspec"
args=()
for file in stdlib/go/{url,html,strconv,regexp,utf8}.rs.wvl; do
    args+=(--bindings "$file")
done
law=("$wvl" spec test "$d/imports.lawspec" --engine standalone \
     --seed 42 --count 512 --target go "${args[@]}")
"${law[@]}" --bindings "$d/imports_bindings.rs.wvl"
sed 's/^    QueryEscape(s)$/    PathEscape(s)/' \
    "$d/imports_bindings.rs.wvl" >"$work/wrong.rs.wvl"
if "${law[@]}" --bindings "$work/wrong.rs.wvl" >"$work/log" 2>&1; then
    echo "query and path methods were interchangeable" >&2
    exit 1
fi
grep -F "go seed=42 count=512 failed law Query and path escaping" "$work/log" || {
    cat "$work/log" >&2
    exit 1
}

# Resolve imports through the normal package path, including a second
# declaration of the same Go package in a different Wavelet module.
cat >"$work/second.rs.wvl" <<'WVL'
foreign URLAgain "go:net/url"
{
    fn QueryEscape(Text) -> Text
}
WVL
"$wvl" build --target go "$d/library.rs.wvl" "$work/second.rs.wvl" \
    -o "$work/control.go"
[[ $(grep -c '^import "net/url"$' "$work/control.go") == 1 ]]
go vet "$work/control.go"
go build -o "$work/program" "$work/control.go"
[[ $("$work/program") == 42 ]]
[[ $("$wvl" run --target go --entry GoLibrary.greet "$d/library.rs.wvl") == "NAÏVE 🐢" ]]
go run "$d/oracle.go" >"$work/expected.rs.wvl"
"$wvl" format "$work/expected.rs.wvl"
[[ $("$wvl" run --target go "$work/expected.rs.wvl") == 242 ]]
echo "Go standard imports passed 242 direct comparisons and shared a URL import"
reject() {
    if "$wvl" build --target go tests/targets/answer.rs.wvl "$d/invalid/$1.rs.wvl" \
        -o "$work/bad.go" >"$work/log" 2>&1; then
        echo "accepted $1" >&2
        exit 1
    fi
    [[ ! -e $work/bad.go ]]
    grep -F "$d/invalid/$1.rs.wvl" "$work/log" | grep -F "$2" || {
        cat "$work/log" >&2
        exit 1
    }
}
reject call 'expected Text'
reject member 'unsupported Go member go:math/bits.OnesCount128'
reject package 'unsupported Go package go:example.org/unknown'
reject result 'expected go:strings.EqualFold(Text, Text) -> Bool'
reject signature 'expected go:math/bits.RotateLeft64(Int, Int) -> Int'
reject cross_package 'unsupported Go member go:html.Quote'
reject url_error 'unsupported Go member go:net/url.PathUnescape'
reject path_alias 'unsupported Go member go:net/url.Clean'
reject regexp_result 'expected go:regexp.QuoteMeta(Text) -> Text'
reject strconv_arg 'expected go:strconv.FormatBool(Bool) -> Text'
reject utf8_arg 'expected go:unicode/utf8.FullRuneInString(Text) -> Bool'
