#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled" WVL_STDLIB="$PWD/stdlib"
d=tests/live
src=stdlib/live/channel.rs.wvl
"$wvl" format --check stdlib/live "$d"
"$wvl" spec fmt --check "$d/channel.lawspec"
law=("$wvl" spec test "$d/channel.lawspec" --engine standalone
     --count 512 --seed 42 --bindings "$d/bindings.rs.wvl")
"${law[@]}" --bindings "$src"
sed 's/epoch == fromEpoch/epoch == epoch/' "$src" >"$work/channel.rs.wvl"
if "${law[@]}" --bindings "$work/channel.rs.wvl" >"$work/log" 2>&1; then
    echo "A stale reply was accepted" >&2
    exit 1
fi
grep -F "failed law A reply belongs" "$work/log"
sed 's/rows == total/rows <= total/' "$src" >"$work/channel.rs.wvl"
if "${law[@]}" --bindings "$work/channel.rs.wvl" >"$work/log" 2>&1; then
    echo "A partial page was counted as a full snapshot" >&2
    exit 1
fi
grep -F "failed law A partial preview" "$work/log"
sed 's/chosen == total/chosen <= total/' "$src" >"$work/channel.rs.wvl"
if "${law[@]}" --bindings "$work/channel.rs.wvl" >"$work/log" 2>&1; then
    echo "An inconsistent selection count was accepted" >&2
    exit 1
fi
grep -F "failed law A selected bucket" "$work/log"
test "$("$wvl" run --entry SessionChecks.main "$src" \
    stdlib/live/session.rs.wvl "$d/session.rs.wvl")" = 42
"$wvl" build --target beam-lib --entry LiveChannel.accepts "$src" \
    -o "$work/wavelet_program.erl"
cp "$d/ports.erl" "$work/"
(cd "$work"; erlc *.erl; erl -noshell -pa . -eval 'ok=ports:run(),halt().')
echo 'BEAM process delegation, cancellation and selective receive passed'
for target in js ts go jvm clr beam wasm arm64-macos x86_64-linux; do
    test "$("$wvl" run --target "$target" "$src" "$d/trace.rs.wvl")" = 42
    echo "ChannelTrace $target passed"
done
