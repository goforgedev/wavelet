#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
root=$PWD
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/legacy"
cd "$tmp"
# The old reference cannot validate these programs for the new CLI.
printf '#!/bin/sh\ntouch "%s"\nexit 0\n' "$tmp/delegated" >legacy
chmod +x legacy
mkdir sample
cat >sample/user.rs.wvl <<'WVL'
module User
import Logic (choose)
export main
fn main()->Int needs { Console } {let p = print(42);choose(21)}
WVL
cat >sample/logic.rs.wvl <<'WVL'
module Logic
export choose, unused
fn choose(n: Int)->Int requires { n > 0 } {n*2}
fn unused(n: Int)-> Int needs {Console} {n}
WVL
cat >sample/other.rs.wvl <<'WVL'
module Other
export main
fn main()->Bool {true}
WVL
"$wvl" check sample >out
test ! -s out
"$wvl" format --check sample
"$wvl" effects sample/user.rs.wvl >observed
grep -Fx $'function\tdeclared\trequired\tcontracts\tconsumed' observed
grep -Fx $'User.main\tConsole\tConsole\t\t' observed
grep -Fx $'Logic.choose\t\t\trequires\t' observed
grep -Fx $'Logic.unused\tConsole\t\t\t' observed
if grep -q '^Other' observed; then exit 1; fi
printf 'fn unparseable(' >sample/broken.rs.wvl
"$wvl" check --entry User.main sample/user.rs.wvl
test "$(cat sample/broken.rs.wvl)" = 'fn unparseable('
rm sample/broken.rs.wvl
for form in rs py ml ex logo law lisp; do
    "$wvl" convert sample --to "$form" -o "$form"
    "$wvl" check "$form"
    "$wvl" effects --entry User.main "$form/user.$form.wvl" >log
    cmp log observed
done
cp py/logic.py.wvl sample/
rm sample/logic.rs.wvl
"$wvl" effects sample/user.rs.wvl >log
cmp log observed
"$wvl" check "$root/examples/armboot"
"$wvl" effects "$root/examples/armboot" >flat
"$wvl" effects "$root/tests/resources/portable/transfer.rs.wvl" >products
grep -Fx $'Transfer.redeem\t\t\t\tvalue' products
grep -Fx $'Transfer.ticket\tState\tState\t\t' products
grep -Fx $'Flat.main\t\t\tensures\t' flat
"$wvl" effects "$root/stdlib/resources/pool.rs.wvl" >pool
grep -Fx $'ResourcePool.openQueue\tState\tState\trequires\t' pool
grep -Fx $'ResourcePool.completeAt\t\t\t\ttask,owner' pool
reject() {
    if "$wvl" "$@" >answer 2>errors; then
        echo "accepted $*" >&2
        exit 1
    fi
    test ! -s answer
    test -s errors
    test ! -e delegated
}
reject check
reject check --entry User.private sample
reject effects --entry Logic.choose sample
reject check --entry library sample
reject effects --ref bogus sample
reject check --target js sample/user.rs.wvl
reject check sample/user.rs.wvl sample/user.rs.wvl
sed 's/needs { Console }//' sample/user.rs.wvl >bad.rs.wvl
for verb in check effects;do
    reject "$verb" bad.rs.wvl sample/logic.py.wvl
    grep -F 'undeclared effects' errors
done
cat >drop.rs.wvl <<'WVL'
module Drop
type Token = linear Int
fn drop(t: Token)->Int {0}
WVL
reject effects drop.rs.wvl
grep -F 'unconsumed linear' errors
printf 'module Wrong\nexport x\nfn x()->Int {false}\n' >wrong.rs.wvl
reject check wrong.rs.wvl
sed 's/!denied/denied/' "$root/tests/verify/flag.rs.wvl" >wrong-proof.rs.wvl
for verb in check effects; do
    reject "$verb" wrong-proof.rs.wvl
    grep -F 'proof failed' errors
done
test ! -e delegated
echo 'Check and effects passed all seven views, mixed imports, grant and value failures'
