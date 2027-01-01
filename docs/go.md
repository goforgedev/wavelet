# Call Go from Wavelet

Import a typed standard library module from a structured Wavelet program. Save this example as `hello.rs.wvl`.

```text
module Hello

import GoStrings (
    ToUpper,
    TrimSpace
)
import GoUTF8 (
    RuneCountInString
)

export
    main

fn main() -> Int
{
    let name = ToUpper(TrimSpace("  turtle 🐢  "));
    RuneCountInString(name)
}
```

Run `wvl run --target go hello.rs.wvl` to get 8. The compiler resolves the imports from the packaged standard library. Go compiles the result offline. The target invokes the standard library functions directly.

## Available packages

| Wavelet module | Go package | Supported functions |
| --- | --- | --- |
| [GoBits](../stdlib/go/bits.rs.wvl) | `math/bits` | 27 fixed-width operations for population count, length, rotation, reversal and zero counts |
| [GoStrings](../stdlib/go/strings.rs.wvl) | `strings` | 22 operations for search, comparison, casing, replacement and trimming |
| [GoPath](../stdlib/go/path.rs.wvl) | `path` | 5 slash-separated path operations with no filesystem access |
| [GoUTF8](../stdlib/go/utf8.rs.wvl) | `unicode/utf8` | 2 operations for validity and scalar count |

Go `Index` and related search functions return **byte offsets**, including −1 for no match. Wavelet `text_len` and `text_slice` work in Unicode scalars. In `"NAÏVE 🐢"`, the turtle starts at byte 7 and scalar 6. Wavelet `text_concat` combines strings. Literals use the compiler's checked scalar decoder.

The fixed-width bit functions take the low 8, 16, 32 or 64 bits of an Int. Results narrower than 64 bits are nonnegative. A 64-bit result preserves its bit pattern in a signed Int. For example, `OnesCount64(-1)` is 64 and `RotateLeft64(1, 63)` is the smallest signed Int. Signed rotation distances wrap modulo the width.

For the same 27 word operations on every target, import
[PortableBits](../stdlib/math/bits.rs.wvl) and include its Wavelet source.
The [library suite](beta13/library.md#fixed-width-words) checks the same
program against both modules.

## Declare a smaller interface

Place a declaration in a sibling `.rs.wvl` file, then import `SmallBits` by name. Package and member names are case-sensitive.

```text
foreign SmallBits "go:math/bits"
{
    fn OnesCount64(Int) -> Int
    fn RotateLeft64(Int, Int) -> Int
}
```

The [binding checker](../compiler/hosted/go.rs.wvl) validates the package, member, parameters and result before emission. Multiple declarations for a package share one Go import. The supported set is closed. Adding arbitrary dependencies, Go modules, pointers, callbacks, error tuples, network access or other side effects requires further compiler work.

## Verify the backend

Use the checkout matching the installed compiler. The original paired compiler needs one extra input, `compiler/hosted/go.rs.wvl`, on its first `rebuild`. Subsequent rebuilds include it automatically. No host frame change is required.

```sh
set -eu
out=$(mktemp -d)
export WVL_REFERENCE="$out/disabled"
export GOPROXY=off GOWORK=off GOTOOLCHAIN=local
wvl targets check go
wvl build --target go tests/targets/go/library.rs.wvl -o "$out/main.go"
go vet "$out/main.go"
go build -o "$out/library" "$out/main.go"
test "$("$out/library")" = 42
for bad in tests/targets/go/invalid/*.rs.wvl
do
  if wvl build --target go tests/targets/answer.rs.wvl "$bad" -o "$out/invalid.go"
  then
    exit 1
  fi
  test ! -e "$out/invalid.go"
done
```

The [integration test](../tests/targets/go/library.rs.wvl) type-checks all four packages, including every generated wrapper, and exercises Unicode, embedded escapes, signed rotation, masking, path cleanup and string replacement. The five negative fixtures check an ill-typed call, missing member, unsupported package, incorrect return type and wrong arity. With Go 1.26.5 the independent build printed 42 and the alternate `GoLibrary.greet` entry returned `NAÏVE 🐢`.
