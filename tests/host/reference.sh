#!/usr/bin/env bash
# No unsupported command can silently run an old checkout in the user's home.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl;; esac
cd "$(dirname "$0")/../.."
export WVL_STDLIB=$PWD/stdlib
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME=$tmp
unset WVL_REFERENCE
cd "$tmp"
old=$HOME/.local/share/wavelet/reference-0.23.0/wvl
mkdir -p "$(dirname "$old")"
cat > "$old" <<'SH'
#!/bin/sh
test -z "${WVL_REFERENCE:-}" || exit 38
printf '%s\n' "$@" > "$HOME/delegated"
exit 37
SH
chmod +x "$old"
status=0
"$wvl" repl --example "two words" >log 2>&1 || status=$?
if [[ $status != 1 || -e delegated ]]; then
    echo "Unexpected default dispatch (status $status)" >&2
    exit 1
fi
grep -F 'WVL_REFERENCE' log
"$wvl" -h >short
"$wvl" --help >long
cmp short long
"$wvl" doctor --json >report
node -e 'if(require("fs").readFileSync("report","utf8").includes("reference-0.23.0"))process.exit(1)'
test ! -e delegated
export WVL_REFERENCE=$old
"$wvl" doctor --json >report
node -e 'const x=JSON.parse(require("fs").readFileSync("report","utf8"));
if(x.reference!==process.env.WVL_REFERENCE)process.exit(1)'
test ! -e delegated
status=0
"$wvl" repl --example "two words" >log 2>&1 || status=$?
test "$status" = 37
grep -F 'WVL_REFERENCE' log
printf '%s\n' repl --example 'two words' >args
cmp args delegated
rm delegated
ln -s "$wvl" loop
for path in "$tmp/loop" "./.local/share/wavelet/reference-0.23.0/wvl"; do
    if WVL_REFERENCE=$path "$wvl" repl >log 2>&1; then exit 1; fi
    grep -F 'WVL_REFERENCE' log
    test ! -e delegated
done
echo 'Reference delegation is explicit, visible and preserves arguments'
