#!/usr/bin/env bash
set -euo pipefail
base=$(cd "$(dirname "$0")" && pwd)
compiler=$1
shift
tail_mode=0
if [[ ${1:-} == --tail ]]; then
    tail_mode=1
    shift
fi
if (($# == 0)); then
    set -- js ts go beam jvm clr wasm arm64-macos x86_64-linux
fi
# Podman on macOS can bind-mount paths inside the user's home directory.
work=$(mktemp -d "$HOME/wavelet-artifacts.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled" GOWORK=off GOPROXY=off GOTOOLCHAIN=local
export DOTNET_NOLOGO=1 DOTNET_CLI_TELEMETRY_OPTOUT=1
cp -R "$base/text" "$base/scalar" "$work/"
for target do
    input="$work/text/runes.rs.wvl"
    entry=Runes.greet
    printf 'Ωé🐢\n' >"$work/expected"
    case "$target" in
        js) name=main.cjs ;;
        ts) name=main.ts ;;
        go) name=main.go ;;
        beam) name=wavelet_program.erl ;;
        jvm) name=WaveletMain.java ;;
        clr) name=Program.cs ;;
        wasm|arm64-macos|x86_64-linux)
            input="$work/scalar/edges.rs.wvl"
            entry=Edges.main
            name=demo
            if [[ $target == wasm ]]; then name=demo.wasm; fi
            printf '%s\n' 5 7 4 3 6 2 42 >"$work/expected"
            ;;
        *) echo "Unknown target $target" >&2; exit 1 ;;
    esac
    if ((tail_mode)); then
        input="$work/scalar/tail.rs.wvl"
        entry=Tail.main
        printf '%s\n' 1 2 4 0 4 2 42 >"$work/expected"
    fi
    dir="$work/$target"
    mkdir "$dir"
    "$compiler" build --target "$target" --entry "$entry" "$input" -o "$dir/$name"
    cp "$dir/$name" "$work/original"
    if "$compiler" build --target "$target" --entry "$entry" "$input" \
        -o "$dir/$name" >"$work/repeat" 2>&1; then
        echo "$target overwrote existing output" >&2
        exit 1
    fi
    cmp "$work/original" "$dir/$name"
    (
        cd "$dir"
        export WVL_ENTRY="$entry"
        nodeopts= javaopts=
        if ((tail_mode)); then
            # Bound the executable stack independently from the compiler.
            nodeopts=--stack-size=512
            javaopts=-Xss512k
        fi
        case "$target" in
            js) node ${nodeopts:+"$nodeopts"} main.cjs ;;
            ts)
                tsc --target ES2020 --module commonjs --skipLibCheck main.ts
                node ${nodeopts:+"$nodeopts"} main.js
                ;;
            go)
                go build -trimpath -o demo main.go
                ./demo
                ;;
            beam)
                erlc wavelet_program.erl
                erl -noshell -pa . -s wavelet_program main -s erlang halt
                ;;
            jvm)
                javac WaveletMain.java
                jar --create --file demo.jar --main-class WaveletMain WaveletMain.class
                java ${javaopts:+"$javaopts"} -jar demo.jar
                ;;
            clr)
                cat >NuGet.Config <<'CONFIG'
<configuration><packageSources><clear/></packageSources></configuration>
CONFIG
                cat >Demo.csproj <<'PROJECT'
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <OutputType>Exe</OutputType>
    <TargetFramework>net10.0</TargetFramework>
    <UseAppHost>false</UseAppHost>
  </PropertyGroup>
</Project>
PROJECT
                dotnet publish Demo.csproj -c Release --self-contained false \
                    -o publish --nologo >&2
                dotnet publish/Demo.dll
                ;;
            wasm)
                node ${nodeopts:+"$nodeopts"} <<'NODE'
const file = require('node:fs').readFileSync('demo.wasm')
const moduleObject = new WebAssembly.Module(file)
const machine = new WebAssembly.Instance(moduleObject, {
  wavelet: {print: n => console.log(String(n))}
})
console.log(String(machine.exports[process.env.WVL_ENTRY]()))
NODE
                ;;
            arm64-macos)
                if ((tail_mode)); then ulimit -s 1024; fi
                ./demo
                ;;
            x86_64-linux)
                if [[ $(uname -sm) == "Linux x86_64" ]]; then
                    if ((tail_mode)); then ulimit -s 1024; fi
                    ./demo
                else
                    options=(--rm --pull=never --network=none)
                    if ((tail_mode)); then
                        options+=(--ulimit stack=1048576:1048576)
                    fi
                    podman run "${options[@]}" \
                        --platform linux/amd64 -v "$dir:/work:ro" -w /work \
                        "$WVL_AMD64_IMAGE" ./demo
                fi
                ;;
        esac
    ) >"$work/result"
    cmp "$work/expected" "$work/result"
    echo "$target artifact passed"
done
