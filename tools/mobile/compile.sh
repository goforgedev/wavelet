#!/usr/bin/env bash
# Compile the library builder from the existing Wavelet compiler modules.
set -euo pipefail
wvl=$(command -v "${1:?pass the compiler}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
out=${2:?pass the output file}
case "$out" in /*) ;; *) out="$PWD/$out";; esac
cd "$(dirname "$0")/../.."
export WVL_STDLIB="$PWD/stdlib"
"$wvl" compile AppleLibrary.main \
    stdlib/compiler/{bytes,java,tokens,types}.rs.wvl \
    compiler/{parser,resolve,types,ir,interfaces,format,native}/*.rs.wvl \
    compiler/driver/{deduce,driver,files,graph,links,scalars}.rs.wvl \
    compiler/verify/{affine,finite}.rs.wvl compiler/wasm/profile.rs.wvl \
    compiler/codegen/js.rs.wvl compiler/browser/profile.rs.wvl \
    tools/mobile/{entry,library}.rs.wvl -o "$out"
