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
| [GoUTF8](../stdlib/go/utf8.rs.wvl) | `unicode/utf8` | 3 operations for validity, scalar count and complete first rune |
| [GoURL](../stdlib/go/url.rs.wvl) | `net/url` | QueryEscape and PathEscape |
| [GoHTML](../stdlib/go/html.rs.wvl) | `html` | EscapeString and UnescapeString |
| [GoStrconv](../stdlib/go/strconv.rs.wvl) | `strconv` | Quote, QuoteToASCII, QuoteToGraphic, CanBackquote and FormatBool |
| [GoRegexp](../stdlib/go/regexp.rs.wvl) | `regexp` | QuoteMeta |

Go `Index` and related search functions return **byte offsets**, including −1 for no match. Wavelet `text_len` and `text_slice` work in Unicode scalars. In `"NAÏVE 🐢"`, the turtle starts at byte 7 and scalar 6. Wavelet `text_concat` combines strings. Literals use the compiler's checked scalar decoder.

The fixed-width bit functions take the low 8, 16, 32 or 64 bits of an Int. Results narrower than 64 bits are nonnegative. A 64-bit result preserves its bit pattern in a signed Int. For example, `OnesCount64(-1)` is 64 and `RotateLeft64(1, 63)` is the smallest signed Int. Signed rotation distances wrap modulo the width.

For the same 27 word operations on every target, import
[PortableBits](../stdlib/math/bits.rs.wvl) and include its Wavelet source.
The [library suite](beta13/library.md#fixed-width-words) checks the same
program against both modules.

## Choose the right escaping rule

Import QueryEscape and PathEscape from GoURL. Calling
`QueryEscape("A+B C")` produces `A%2BB+C`. The same text in a single
path segment becomes `A+B%20C` with `PathEscape`. Both encode a slash.
For multi-target code, use [EscapedText](../stdlib/encoding/escaped.rs.wvl)
and the strict UTF-8 checks there. Go URL decoders can return non-text bytes
alongside an error, which the foreign Text signature cannot carry.

`GoStrconv.Quote` makes a Go string literal. Use the
[typed JSON writer](encoding.md#build-a-typed-json-reply) for JSON.
`GoHTML.EscapeString` handles five HTML characters and
`UnescapeString` decodes character references once. The pair only
transforms text. `GoRegexp.QuoteMeta` escapes literal text for Go regular
expressions. It does not compile or execute an expression.

Each module calls the installed Go implementation. Unicode rules and
entity tables therefore come from the selected Go version.
[Reference behavior](beta13/library.md#typed-go-imports) records the
pinned source and test cases.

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

The [integration test](../tests/targets/go/library.rs.wvl) checks all
eight packages and compiles all 67 declarations. With Go 1.26.5 the
independent build printed 42 and the alternate `GoLibrary.greet` entry
returned `NAÏVE 🐢`. Run the additional offline check with a compiler
rebuilt from this source tree.

```sh
bash tests/targets/go/check.sh /absolute/path/to/wvl
```

The [test script](../tests/targets/go/check.sh) verifies Go package
deduplication, compares 242 results against the installed library,
executes five [laws](../tests/targets/go/imports.lawspec) on Go, and
requires a deliberate query/path substitution to falsify its named law.
Each of 11 negative fixtures must fail before writing Go output and
report its own source path and expected diagnostic.
