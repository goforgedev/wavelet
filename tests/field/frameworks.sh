#!/usr/bin/env bash
# Native test discovery must work for both a valid and an invalid model.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl;; esac
shift
if (( ! $# )); then set -- haskell rust swift; fi
base=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_REFERENCE="$tmp/unavailable"
cp -R "$base"/frameworks/. "$tmp/"
cp "$base/two.lawspec" "$tmp/"
cd "$tmp"
sed 's/when Nil then b/when Nil then [1]/' two.lawspec >wrong.lawspec
for target in "$@"; do
    case "$target" in
        rust) file=src/model.rs; cmd=(cargo test); name=append_identity
              pass='1 passed'; fail='minimal failing input' ;;
        haskell) file=LawModel.hs; cmd=(stack test); name=appendIdentity
                 pass='100 tests'; fail='Failed' ;;
        swift) file=Tests/ModelsTests/LawModel.swift; cmd=(swift test)
               name=appendIdentity; pass='passed'; fail='Expectation failed' ;;
        *) exit 2 ;;
    esac
    for spec in two wrong; do
        "$wvl" spec generate "$spec.lawspec" --target "$target" > "$target/$file"
        rc=0
        (cd "$target"; "${cmd[@]}") >log 2>&1 || rc=$?
        if [[ $spec == two ]]; then
            test "$rc" = 0 && grep -qi "$pass" log || { tail -50 log; exit 1; }
        else
            test "$rc" != 0 && grep -qi "$name" log && grep -qi "$fail" log ||
                { tail -50 log; exit 1; }
        fi
        echo "$target $spec matched the expected native verdict"
    done
done
