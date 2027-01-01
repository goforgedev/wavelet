#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled" WVL_STDLIB="$PWD/stdlib"
d=tests/targets/beam_library
module=Value
file="$d/value.rs.wvl"
"$wvl" format --check "$d"
build() {
    mkdir "$work/$1"
    "$wvl" build --target beam-lib --entry "$module.$1" "$file" \
        -o "$work/$1/wavelet_program.erl"
    (cd "$work/$1"; erlc wavelet_program.erl
     erl -noshell -pa . -eval "$2,halt().")
}
build show '
    S = <<"𝄞β"/utf8>>, C = <<"🐢"/utf8>>,
    <<"𝄞🐢"/utf8>> = wavelet_program:call(S,C,true,1),
    S = wavelet_program:call(S,C,false,2),
    false = erlang:function_exported(wavelet_program,main,0),
    false = erlang:function_exported(wavelet_program,f3,1),
    lists:foreach(fun(Args) ->
        case catch apply(wavelet_program,call,Args) of
            {'\''EXIT'\'',_} -> ok;
            _ -> error({accepted,Args})
        end
    end, [[S,C,true,3],[S,C,true,-1],[S,C,0,1],[S,C,true,0.0],
          [S,<<>>,true,0],[S,S,true,1],[S,<<255>>,true,0],
          [<<192,128>>,C,false,0],[<<240>>,C,false,0],
          [<<237,160,128>>,C,false,0],["list",C,true,0]])'
build first '<<"β"/utf8>> = wavelet_program:call(<<"βZ"/utf8>>)'
build echo '
    Max = 9223372036854775807, Min = -Max-1,
    Max = wavelet_program:call(Max), Min = wavelet_program:call(Min),
    {'\''EXIT'\'',_} = (catch wavelet_program:call(Max+1)),
    {'\''EXIT'\'',_} = (catch wavelet_program:call(Min-1))'
build main '42 = wavelet_program:call()'
module=Mixed
file="$d/mixed.rs.wvl"
build scalar '42 = wavelet_program:call(41)'
for entry in Value.hidden Value.effect Value.missing Mixed.holder Mixed.key Mixed.identity; do
    case $entry in
        Value.*) file="$d/value.rs.wvl" ;;
        Mixed.*) file="$d/mixed.rs.wvl" ;;
    esac
    if "$wvl" build --target beam-lib --entry "$entry" "$file" \
        -o "$work/rejected.erl" >"$work/log" 2>&1; then
        echo "Unexpected BEAM export of $entry" >&2
        exit 1
    fi
    grep -F 'expected an exported pure scalar function' "$work/log"
    test ! -e "$work/rejected.erl"
done
echo "BEAM exports and scalar boundaries passed"
# Two checked exports from the same input can coexist in one OTP code path.
for pair in echo:number first:label; do
    "$wvl" build --target beam-lib --entry "Value.${pair%:*}" \
        "$d/value.rs.wvl" -o "$work/${pair#*:}.erl"
done
(cd "$work"; erlc -Werror number.erl label.erl
 erl -noshell -pa . -eval '
     42 = number:call(42),
     <<"β"/utf8>> = label:call(<<"βZ"/utf8>>),
     false = erlang:function_exported(number, echo, 1),
     false = erlang:function_exported(label, first, 1),
     halt().')
for bad in '.erl' '1.erl' 'a b.erl' 'one.two.erl' "x').erl" 'a.beam'; do
    if "$wvl" build --target beam-lib --entry Value.echo "$d/value.rs.wvl" \
        -o "$work/$bad" >"$work/log" 2>&1; then exit 1; fi
    grep -q 'name.erl' "$work/log"
    test ! -e "$work/$bad"
done
if "$wvl" run --target beam-lib --entry Value.echo "$d/value.rs.wvl" \
    >"$work/log" 2>&1; then exit 1; fi
grep -q 'use build --target beam-lib' "$work/log"
"$wvl" build --help | grep -q 'beam-lib'
echo 'Independent BEAM modules, build-only mode and name validation passed'
