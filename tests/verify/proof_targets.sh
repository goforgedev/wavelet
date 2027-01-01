#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
if (($#)); then shift; fi
if (($# == 0)); then
    set -- js ts go beam jvm clr wasm arm64-macos x86_64-linux
fi
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
export GOWORK=off GOPROXY=off GOTOOLCHAIN=local DOTNET_NOLOGO=1
export DOTNET_CLI_TELEMETRY_OPTOUT=1
kernel=(stdlib/compiler/bytes.rs.wvl compiler/parser/*.rs.wvl
    compiler/kernel/{term,reduce,infer,replay}.rs.wvl)
"$wvl" compile DecisionTrace.main "${kernel[@]}" compiler/kernel/{affine,boolean}.rs.wvl \
    tests/verify/decision_trace.rs.wvl -o "$tmp/decision.cjs"
"$wvl" compile VectorTrace.main "${kernel[@]}" compiler/kernel/vector.rs.wvl \
    tests/verify/vector_trace.rs.wvl -o "$tmp/vector.cjs"
cp tests/verify/{decision,vector}.rs.wvl "$tmp/"
cd "$tmp"
sed 's/either && !both/either \&\& both/' decision.rs.wvl > false.rs.wvl
sed 's/left != right/left/;s/either && !both/either \&\& left/' \
    decision.rs.wvl > changed.rs.wvl
sed '/^fn extend(/,/^}/s/Bits_push(xs, bit)/Bits_push(xs, false)/' \
    vector.rs.wvl > alternate.rs.wvl
sed '/^fn extend(/,/^}/s/Bits_len(xs) + 1/Bits_len(xs) + 2/' \
    vector.rs.wvl > drift.rs.wvl
# A malformed or stale proof cannot supply the expected trace. The
# runners explicitly test changed claims and a false trust annotation.
mask=$(node decision.cjs < decision.rs.wvl)
changed=$(node decision.cjs < changed.rs.wvl)
invalid=$(node decision.cjs < false.rs.wvl)
vector=$(node vector.cjs < vector.rs.wvl)
alternative=$(node vector.cjs < alternate.rs.wvl)
drift=$(node vector.cjs < drift.rs.wvl)
test "$mask/$changed/$invalid" = 6/12/-1
test "$vector/$alternative/$drift" = 26/18/-1
rejectBuild() {
    if "$wvl" build --target "$target" "$1" -o refused >log 2>&1; then
        echo "unexpected $target build of $1" >&2
        exit 1
    fi
    test ! -e refused
    grep -Fq "$2" log || { cat log; exit 1; }
}
compare() {
    local actual
    actual=$("$wvl" run --target "$target" --entry "$1" "$2")
    if test "$actual" != "$3"; then
        echo "$target $1 from $2 produced $actual, kernel yielded $3" >&2
        exit 1
    fi
}
for target; do
    case "$target" in
        js) failure="requires failed";;
        wasm) failure="Wavelet: unreachable";;
        beam) failure="wavelet_trap";;
        ts|go|jvm|clr|arm64-macos|x86_64-linux) failure="Wavelet trap";;
        *) echo "unknown target $target" >&2; exit 1;;
    esac
    compare Decision.main decision.rs.wvl "$mask"
    compare Decision.main changed.rs.wvl "$changed"
    if "$wvl" run --target "$target" --entry Decision.denied decision.rs.wvl >log 2>&1; then
        echo "$target accepted a disabled assignment" >&2
        exit 1
    fi
    grep -Fq "$failure" log || { cat log; exit 1; }
    rejectBuild false.rs.wvl 'proof failed for left=false, right=true'
    if test "$target" = js; then
        compare CheckedVector.observed vector.rs.wvl "$vector"
        compare CheckedVector.observed alternate.rs.wvl "$alternative"
        rejectBuild drift.rs.wvl 'vector length proof failed'
        status="vector $vector/$alternative"
    else
        rejectBuild vector.rs.wvl 'CheckedVector.extend: unsupported signature'
        status='vector signature rejected before output'
    fi
    echo "$target Boolean $mask/$changed, guard trapped, $status"
done
