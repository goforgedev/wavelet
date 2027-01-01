# Portable Go and Go+ library checks

The [sdk work item](../roadmap/frontier.json) tracks library coverage.
These functions are written in Wavelet. They require no foreign modules,
network access, files or mutable host capabilities. Host transport and
package distribution still require separate qualification.

## Reproduce the inventory

[Go 1.26.5 on macOS arm64](go-stdlib.txt) lists 176 public standard
package paths. Other installations can differ. The [Go+ method list](xgo-methods.tsv)
records 56 declarations on strings and string slices. Go+ is now XGo.
Its [builtin registry](https://github.com/goplus/xgo/blob/80e3d6a1446e7d7715b4aa66e08684463747df8b/cl/builtin.go#L91-L124)
adds methods to the [GoGen v1.26.7 registry](https://github.com/goplus/gogen/blob/v1.26.7/builtin.go#L890-L945)
pinned in [go.mod](https://github.com/goplus/xgo/blob/80e3d6a1446e7d7715b4aa66e08684463747df8b/go.mod).
The inventory script fetches these two registries and checks their digests.
Run the following from the checkout with a fresh output directory.

```sh
bash tests/library/inventory.sh .artifacts/go-inventory
diff -u docs/beta13/go-stdlib.txt .artifacts/go-inventory/go-stdlib.txt
diff -u docs/beta13/xgo-methods.tsv .artifacts/go-inventory/xgo-methods.tsv
```

A registry entry identifies a reference behavior. The table below lists
only the exercised implementations. XGo's method syntax and Go's arbitrary
byte strings are outside the portable Text interface.

## Reference behavior and limits

| Wavelet operation | Reference | Behavior |
| --- | --- | --- |
| [TextSearch](../../stdlib/text/search.rs.wvl) utf8Length, byteOffset, scalarOffset | XGo Len, [Go UTF-8](https://github.com/golang/go/blob/go1.26.5/src/unicode/utf8/utf8.go) | End offsets are valid. Negative, out-of-range and interior-byte offsets return −1. |
| index, lastIndex, indexAny, lastIndexAny, contains, containsAny | [Go strings search](https://github.com/golang/go/blob/go1.26.5/src/strings/strings_test.go#L233-L238) | Positions count Unicode scalars. Use byteOffset for the Go result. An empty substring matches both boundaries. An empty set matches nothing. |
| compare | [Go Compare](https://github.com/golang/go/blob/go1.26.5/src/strings/compare_test.go#L37-L49) | Returns −1, 0 or 1. Scalar order agrees with UTF-8 lexical order on valid text. |
| hasPrefix, hasSuffix, trimPrefix, trimSuffix | [Go strings](https://github.com/golang/go/blob/go1.26.5/src/strings/strings.go) | A trim removes at most one matching affix. |
| trim, trimLeft, trimRight, trimSpace | [Go trim tests](https://github.com/golang/go/blob/go1.26.5/src/strings/strings_test.go#L888-L980) | Cutsets contain scalars. trimSpace uses Unicode White_Space and preserves U+200B and U+FEFF. |
| [TextReplace](../../stdlib/text/replace.rs.wvl) count, replace, replaceAll | [Go replacement tests](https://github.com/golang/go/blob/go1.26.5/src/strings/strings_test.go#L1446-L1495) and [Count](https://github.com/golang/go/blob/go1.26.5/src/strings/strings_test.go#L1779-L1806) | Matches consume the full pattern, left to right. Empty patterns match every scalar boundary. A negative limit means all matches. |
| repeat | [Go Repeat](https://github.com/golang/go/blob/go1.26.5/src/strings/strings.go) | Contracts reject negative counts and overflowing scalar lengths. Callers must still budget for host allocation and byte limits. |

The balanced search avoids one call frame per character. Comparison and
substring search allocate intermediate slices. Repetitive long patterns
can take quadratic time. No normalization or case folding occurs.

## Tests

Use beta.12 or a matching rebuilt compiler, Node 26 and local target
toolchains. These tests use the installed Go library offline.

```sh
bash tests/library/check.sh /absolute/path/to/wvl
```

The [runner](../../tests/library/check.sh) checks the source format, runs
LawSpec with 512 trials and seed 42, requires the named law to fail on a
mutation, and compares the compiled web module against a Go oracle. Each
smoke test separately runs on JS, TS, Go, BEAM, JVM and CLR. Wasm and native
executables currently lack Text. Set `WVL_LIBRARY_TARGETS=js` for a
shorter local iteration.

| Module | LawSpec tests | Negative control | Direct comparisons |
| --- | --- | --- | --- |
| TextSearch | [5 laws](../../tests/library/text/search.lawspec) | Treat a four-byte scalar as three bytes | [18,158](../../tests/library/oracle/search.go) |
| TextReplace | [5 laws](../../tests/library/text/replace.lawspec) | Append one extra replacement when the quota ends before the last boundary | [6,672](../../tests/library/oracle/replace.go) |

Still open are byte-oriented search, locale and casing, collection methods,
number conversions, quoting and wider package coverage.
The [Go target bindings](../go.md) provide additional Go-only calls.
