#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled" WVL_STDLIB="$PWD/stdlib"
d=tests/live/actor
src=stdlib/pi/reply.rs.wvl
"$wvl" format --check "$src" "$d"
"$wvl" spec fmt --check "$d/authority.lawspec"
law=("$wvl" spec test "$d/authority.lawspec" --engine standalone
     --count 512 --seed 7331 --bindings "$d/bindings.rs.wvl")
"${law[@]}" --bindings "$src"
sed 's/event == 2 && callerOwns && currentKey/event == 2 \&\& callerOwns/' \
    "$src" >"$work/forged.rs.wvl"
if "${law[@]}" --bindings "$work/forged.rs.wvl" >"$work/log" 2>&1; then
    echo "accepted expired grant" >&2
    exit 1
fi
grep -F 'failed law A retired endpoint' "$work/log"
"$wvl" build --target beam-lib --entry ReplyAuthority.decision "$src" \
    -o "$work/wavelet_program.erl"
cp "$d"/*.erl "$work/"
cd "$work"
erlc -Werror *.erl
erl -noshell -pa . -eval 'logger:set_primary_config(level,error),
  ok=actor_test:run(),halt().'
echo 'OTP transfer, cancellation, monitor failure and restart passed'
