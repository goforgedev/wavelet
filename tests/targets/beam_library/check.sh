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
        -o "$work/out" >"$work/log" 2>&1; then
        echo "Unexpected BEAM export of $entry" >&2
        exit 1
    fi
    grep -F 'expected an exported pure scalar function' "$work/log"
    test ! -e "$work/out"
done
echo "BEAM exports and scalar boundaries passed"
