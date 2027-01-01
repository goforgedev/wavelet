# Portable Go and Go+ library checks

The [sdk work item](../roadmap/frontier.json) tracks library coverage.
These operations are written in Wavelet. The in-memory modules use no
foreign modules, network access or files. The stream adapters require
an explicit Reader grant. Host transport and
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
bash tests/library/inventory.sh .artifacts/go-inventory /absolute/path/to/wvl
diff -u docs/beta13/go-stdlib.txt .artifacts/go-inventory/go-stdlib.txt
diff -u docs/beta13/xgo-methods.tsv .artifacts/go-inventory/xgo-methods.tsv
diff -u docs/beta13/xgo-other.tsv .artifacts/go-inventory/xgo-other.tsv
node tests/library/catalog.mjs
```

The [Go references](go-references.tsv) link 31 public package paths to
56 of the 59 in-memory modules exercised here. IntRange, RangeCursor and
WideArithmetic track
XGo separately. Each row covers specific operations.
Packages absent from this table remain unassessed by this suite.
The [XGo coverage table](xgo-coverage.tsv) matches all 56 entries in
registry order. It records 35 scalar operations, 20 JS vector operations
and one explicit JS slice view. The [catalog check](../../tests/library/catalog.mjs)
validates the inventories and module registrations. The differential
runner also requires every mapped function to occur in its actual
comparison stream.

A registry entry identifies a reference behavior. The table below lists
only the exercised implementations. XGo's method syntax and Go's arbitrary
byte strings are outside the portable Text interface.

### Typed Go imports

[GoBindings](../../compiler/hosted/go.rs.wvl) links 90 fixed signatures
across nine packages. The new entries here require a rebuilt compiler
and the matching standard library. This target-specific comparison is
separate from the portable package counts above.

| Module | Reference at Go 1.26.5 | Scope |
| --- | --- | --- |
| GoURL | [QueryEscape and PathEscape](https://github.com/golang/go/blob/go1.26.5/src/net/url/url.go#L180-L197) | Escape a query field or one path component. The Go foreign Text ABI excludes byte decoders returning error pairs. |
| GoHTML | [EscapeString and UnescapeString](https://github.com/golang/go/blob/go1.26.5/src/html/escape.go#L166-L216) | Escape HTML text and decode named or numeric entities once. |
| GoStrconv | [Quoting](https://github.com/golang/go/blob/go1.26.5/src/strconv/quote.go#L117-L153), [CanBackquote](https://github.com/golang/go/blob/go1.26.5/src/strconv/quote.go#L203-L238), [FormatBool](https://github.com/golang/go/blob/go1.26.5/src/strconv/number.go#L28-L34) | Quote, QuoteToASCII and QuoteToGraphic produce Go string literals. FormatBool accepts a Bool directly. |
| GoRegexp | [QuoteMeta](https://github.com/golang/go/blob/go1.26.5/src/regexp/regexp.go#L696-L727) | Literal metacharacter escaping only. |
| GoUnicode | [Predicates](https://github.com/golang/go/blob/go1.26.5/src/unicode/graphic.go#L36-L151), [digits](https://github.com/golang/go/blob/go1.26.5/src/unicode/digit.go#L5-L15), [case and folding](https://github.com/golang/go/blob/go1.26.5/src/unicode/letter.go#L183-L389) | Single Char input and Char or Bool output. Thirteen categories, three case conversions and SimpleFold. |
| GoStrings | [ContainsRune and IndexRune](https://github.com/golang/go/blob/go1.26.5/src/strings/strings.go#L70-L151) | Text and Char arguments. The first match gives the UTF-8 byte position. |
| GoStrconv | [Rune quotation](https://github.com/golang/go/blob/go1.26.5/src/strconv/quote.go#L156-L201) | Three Go rune literal formats for a single Char. |
| GoUTF8 | [RuneLen](https://github.com/golang/go/blob/go1.26.5/src/unicode/utf8/utf8.go#L343-L363) | UTF-8 width in bytes for one Unicode scalar. |
| GoUTF8 | [FullRuneInString](https://github.com/golang/go/blob/go1.26.5/src/unicode/utf8/utf8.go#L129-L150) | The first scalar is complete in any nonempty Wavelet Text. Invalid byte prefixes are outside the Text profile. |

Run `bash tests/targets/go/check.sh /absolute/path/to/wvl` offline.
The [oracle](../../tests/targets/go/oracle.go) builds Wavelet tests from
22 inputs to the 11 text and Boolean operations plus 33 scalars to
all 23 new rune signatures. Cases include embedded NULs, Unicode
boundaries, Deseret case pairs, titlecase letters, Greek final sigma,
combining marks and malformed entities.
The [laws](../../tests/targets/go/imports.lawspec) use seed 42 and count
512 on Go. The runner also checks wrong signatures, missing error
results, alias confusion and output suppression on all 15 compile-time
negative fixtures. A surrogate code point must trap before conversion. See [the Go bridge](../go.md).

### Other registry entries

The separate [registry inventory](xgo-other.tsv) contains 33 further
declarations. It records the [XGo type and function registrations](https://github.com/goplus/xgo/blob/80e3d6a1446e7d7715b4aa66e08684463747df8b/cl/builtin.go#L27-L79)
and [GoGen receiver methods](https://github.com/goplus/gogen/blob/v1.26.7/builtin.go#L848-L967)
outside the two string receivers. The registries can add methods
conditionally when imports resolve. Entries below describe coverage
in this suite only.

| Reference declarations | Coverage |
| --- | --- |
| int.String, int64.String, uint64.String | Strconv tests decimal itoa, formatInt and formatUint. Signed Int uses width 64 on this host. |
| float64.String | FloatParse formats an IEEE 754 word as the shortest general decimal spelling. |
| os.File.XGo_Enum, lines, blines | GrantLines exposes an explicit line cursor and [byte and text visitors](#xgo-line-iteration). The optional XGo comparison checks early exit and input limits. |
| open, create | Named readers and exclusive writers use explicit grants. Ambient paths and truncating an existing file remain outside this profile. |
| Slice Len and Cap, channel Len | Immutable text vectors and TextSlice cover the string case. Generic receiver capacity and channel behavior remain open. |
| echo, print, println, printf, errorf, fprint, fprintln, fprintf, sprint, sprintln, sprintf, errorln, fatal | The target profile has integer Console output. Go formatting, error and termination semantics remain open. |
| uint128, int128 | [WideArithmetic](#two-word-integer-arithmetic) handles paired words, wrapping addition, subtraction, multiplication and ordering. General numeric types and operators remain open. |
| bigint, bigrat, bigfloat | Open. |
| newRange | IntRange exposes the half-open sequence by index on all nine targets. RangeCursor returns an immutable cursor on JS. |
| type, any | Reflection and dynamic interface semantics remain open. |

## Reference behavior and limits

| Wavelet operation | Reference | Behavior |
| --- | --- | --- |
| [TextSearch](../../stdlib/text/search.rs.wvl) utf8Length, byteOffset, scalarOffset | XGo Len, [Go UTF-8](https://github.com/golang/go/blob/go1.26.5/src/unicode/utf8/utf8.go) | End offsets are valid. Negative, out-of-range and interior-byte offsets return −1. |
| index, lastIndex, indexAny, lastIndexAny, contains, containsAny | [Go strings search](https://github.com/golang/go/blob/go1.26.5/src/strings/strings_test.go#L233-L238) | Positions count Unicode scalars. Use byteOffset for the Go result. An empty substring matches both boundaries. An empty set matches nothing. |
| indexRune, containsRune | [Go rune search](https://github.com/golang/go/blob/go1.26.5/src/strings/strings_test.go#L306-L382) | The input point must be a Unicode scalar. The result of indexRune counts scalars. |
| indexByte, lastIndexByte, utf8Width, utf8Byte | [Go byte search](https://github.com/golang/go/blob/go1.26.5/src/strings/strings_test.go#L240-L268) and [UTF-8](https://github.com/golang/go/blob/go1.26.5/src/unicode/utf8/utf8.go) | Byte search can find continuation bytes. utf8Width returns zero for invalid points. utf8Byte returns −1 for invalid points or byte positions. |
| compare | [Go Compare](https://github.com/golang/go/blob/go1.26.5/src/strings/compare_test.go#L37-L49) | Returns −1, 0 or 1. Scalar order agrees with UTF-8 lexical order on valid text. |
| hasPrefix, hasSuffix, trimPrefix, trimSuffix | [Go strings](https://github.com/golang/go/blob/go1.26.5/src/strings/strings.go) | A trim removes at most one matching affix. |
| trim, trimLeft, trimRight, trimSpace, spaceSet | [Go trim tests](https://github.com/golang/go/blob/go1.26.5/src/strings/strings_test.go#L888-L980) | Cutsets contain scalars. trimSpace uses Unicode White_Space and preserves U+200B and U+FEFF. |
| [TextReplace](../../stdlib/text/replace.rs.wvl) count, afterMatches, replace, replaceAll | [Go replacement tests](https://github.com/golang/go/blob/go1.26.5/src/strings/strings_test.go#L1446-L1495) and [Count](https://github.com/golang/go/blob/go1.26.5/src/strings/strings_test.go#L1779-L1806) | Matches consume the full pattern, left to right. Empty patterns match every scalar boundary. A negative limit means all matches. |
| repeat | [Go Repeat](https://github.com/golang/go/blob/go1.26.5/src/strings/strings.go) | Contracts reject negative counts and overflowing scalar lengths. Callers must still budget for host allocation and byte limits. |
| [Strconv](../../stdlib/text/strconv.rs.wvl) validInt, parseInt, atoi, validUint, parseUint | [Go integer parsing tests](https://github.com/golang/go/blob/go1.26.5/src/internal/strconv/atoi_test.go) and [integer literal syntax](https://go.dev/ref/spec#Integer_literals) | Bases 2–36 or 0 for inference. Only base 0 allows separators. Width 0 selects 64 bits. Widths 1–64 have explicit range checks. |
| formatInt, formatUint, itoa | [Go formatting tests](https://github.com/golang/go/blob/go1.26.5/src/internal/strconv/itoa_test.go) | Bases 2–36 use lowercase digits. Invalid output bases fail the contract. Uint64 preserves the bit pattern in a signed Int. |
| validBool, parseBool, formatBool | [Go Boolean tests](https://github.com/golang/go/blob/go1.26.5/src/internal/strconv/atob_test.go) | Exactly the twelve Go spellings parse. Output is lowercase true or false. |
| [SlashPath](../../stdlib/path/slash.rs.wvl) clean, join, dir, base, ext, isAbs, splitDir, splitFile | [Go path tests](https://github.com/golang/go/blob/go1.26.5/src/path/path_test.go) | Lexical slash paths. join accepts two parts. Split keeps original separators. Empty paths clean to a dot. |
| validPath | [Go io/fs.ValidPath](https://github.com/golang/go/blob/go1.26.5/src/io/fs/fs.go#L54-L85) and [tests](https://github.com/golang/go/blob/go1.26.5/src/io/fs/fs_test.go#L12-L50) | Check the original spelling. A dot names the root. Other components must be nonempty and different from a dot or double dot. |
| [EscapedText](../../stdlib/encoding/escaped.rs.wvl) hexEncode, validHex, hexDecode, bytePair, hexByte | [Go hex tests](https://github.com/golang/go/blob/go1.26.5/src/encoding/hex/hex_test.go) | Encodes UTF-8 as lowercase hex and accepts both cases on input. Odd lengths and invalid UTF-8 return the supplied fallback. |
| queryEscape, queryUnescape, pathEscape, pathUnescape, validEscapes | [Go URL tests](https://github.com/golang/go/blob/go1.26.5/src/net/url/url_test.go#L1046-L1118) and [allowed characters](https://github.com/golang/go/blob/go1.26.5/src/net/url/gen_encoding_table.go#L190-L193) | Escapes a single query value or a single path segment. A literal plus decodes as a space only in query mode. The complete decoded value must be UTF-8. |
| [TextParts](../../stdlib/text/parts.rs.wvl) splitCount, splitStart, splitAt, splitAfterAt | [Go Split and SplitAfter tests](https://github.com/golang/go/blob/go1.26.5/src/strings/strings_test.go#L476-L546) | Count and index SplitN or SplitAfterN without materializing a vector. A zero limit yields zero parts. A negative limit is unbounded. The last part retains the unsplit remainder. |
| fieldCount, fieldStart, fieldAt | [Go Fields tests](https://github.com/golang/go/blob/go1.26.5/src/strings/strings_test.go#L549-L589) | Runs of Unicode White_Space separate nonempty fields. Positions count scalars and start at zero. |
| [TextList](../../stdlib/text/list.rs.wvl) split, splitN, splitAfter, splitAfterN, fields, length, join | [Go strings](https://github.com/golang/go/blob/go1.26.5/src/strings/strings.go#L289-L421) | JS vector profile. Go's nil split for limit zero becomes an empty vector. |
| repeatEach, replaceEach, replaceAllEach, trimEach, trimSpaceEach, trimLeftEach, trimRightEach, trimPrefixEach, trimSuffixEach | [XGo string slice methods](https://github.com/qiniu/x/blob/v1.19.3/stringslice/stringslice.go#L62-L139) | Transform each element into a new vector in order. Preserve empty values. The oracle applies the corresponding Go strings operation to each element. |
| [TextCase](../../stdlib/text/case.rs.wvl) upperRune, lowerRune, titleRune, simpleFold | [Go Unicode tests](https://github.com/golang/go/blob/go1.26.5/src/unicode/letter_test.go#L286-L329) and [SimpleFold](https://github.com/golang/go/blob/go1.26.5/src/unicode/letter_test.go#L425-L452) | Unicode 15.0.0 simple mappings. Invalid input integers remain unchanged. Simple folding visits each equivalent scalar in order and wraps. |
| toUpper, toLower, toTitle, equalFold, capitalize | [Go strings](https://github.com/golang/go/blob/go1.26.5/src/strings/strings_test.go#L1738-L1761) and [XGo Capitalize](https://github.com/qiniu/x/blob/v1.19.3/stringutil/utils.go#L40-L51) | Convert scalars independently. capitalize uppercases only the first scalar. equalFold compares simple folding classes and does no normalization. |
| [TextListCase](../../stdlib/text/list_case.rs.wvl) upperEach, lowerEach, titleEach, capitalizeEach | [XGo case methods](https://github.com/qiniu/x/blob/v1.19.3/stringslice/stringslice.go#L26-L60) | Applies the corresponding TextCase operation through TextList.mapped. JS vector profile only. |
| TextCase isPrint, isGraphic | [Go Unicode](https://github.com/golang/go/blob/go1.26.5/src/unicode/graphic.go) | Graphic scalars include Unicode space separators beyond ASCII space. |
| [TextQuote](../../stdlib/text/quote.rs.wvl) quote, quoteToASCII, quoteToGraphic, canBackquote | [Go string quoting tests](https://github.com/golang/go/blob/go1.26.5/src/strconv/quote_test.go#L61-L93) | Produces Go literal syntax. A raw single-line spelling must exclude backticks, BOM, DEL and ASCII controls other than tab. |
| quoteRune, quoteRuneToASCII, quoteRuneToGraphic | [Go rune quoting tests](https://github.com/golang/go/blob/go1.26.5/src/strconv/quote_test.go#L146-L178) | Single-quoted output. Out-of-range integers and surrogate points map to U+FFFD. |
| [TextUnquote](../../stdlib/text/unquote.rs.wvl) validLiteral, validQuotedText, unquote, unquoteHex | [Go Unquote tests](https://github.com/golang/go/blob/go1.26.5/src/strconv/quote_test.go#L228-L326) and [Go literal syntax](https://go.dev/ref/spec#String_literals) | Interpreted strings, rune literals and raw strings. A single quote must enclose one token. Raw strings drop carriage returns. Byte escapes can span a scalar. |
| [SectionReader](../../stdlib/io/section.rs.wvl) section, fromBytes, seek, readNext, readAt, size, position, issue, part, data | [Go SectionReader](https://github.com/golang/go/blob/go1.26.5/src/io/io.go#L482-L565) and [tests](https://github.com/golang/go/blob/go1.26.5/src/io/io_test.go#L356-L474) | Seek and read within a retained ByteView on JS. Reads return an immutable cursor and a result span. |
| [Archive](../../stdlib/encoding/archive.rs.wvl) unpackDescriptors and matchesDescriptor | [Go archive/zip writer](https://github.com/golang/go/blob/go1.26.5/src/archive/zip/writer.go#L604-L638), [reader](https://github.com/golang/go/blob/go1.26.5/src/archive/zip/reader.go#L529-L567) and [ZIP specification](https://pkware.cachefly.net/webdocs/casestudies/APPNOTE.TXT) §4.3.9 | Read a bounded ZIP32 archive created by a streaming writer. Archive extraction and streaming decompression remain outside the profile. |
| Archive.storedSize, packStored | [Go ZIP CreateRaw](https://github.com/golang/go/blob/go1.26.5/src/archive/zip/writer.go#L431-L469), [Close](https://github.com/golang/go/blob/go1.26.5/src/archive/zip/writer.go#L78-L206) | Exact sizing and deterministic ZIP32 Store output for regular files with fixed metadata on JS. |
| Archive.crc32, crc32Update, crc32IEEE, crc32Castagnoli, crc32Koopman | [Go hash/crc32](https://pkg.go.dev/hash/crc32#Update), [portable update](https://github.com/golang/go/blob/go1.26.5/src/hash/crc32/crc32_generic.go#L20-L53) and [cross checks](https://github.com/golang/go/blob/go1.26.5/src/hash/crc32/crc32_test.go#L77-L129) | Incremental checksums of byte views using unsigned 32-bit values represented by Int. Start at zero. |
| [Zlib](../../stdlib/compress/zlib.rs.wvl) decode, decodeWindowed, windowSize, encode, storedSize, adler32 and adler32Update | [RFC 1950](https://www.rfc-editor.org/rfc/rfc1950), [Go zlib](https://github.com/golang/go/blob/go1.26.5/src/compress/zlib/reader.go#L74-L180) and [Adler-32](https://github.com/golang/go/blob/go1.26.5/src/hash/adler32/adler32.go#L87-L129) | Checked 256-byte to 32 KiB histories, complete payload and checksum. Stored blocks on write. |
| [Png](../../stdlib/image/png.rs.wvl) inspect, decodePng, encodePng and sizing | [PNG filters](https://www.w3.org/TR/png-3/#9Filters), [Go scanlines](https://github.com/golang/go/blob/go1.26.5/src/image/png/reader.go#L411-L785) and [chunk writer](https://github.com/golang/go/blob/go1.26.5/src/image/png/writer.go#L96-L168) | Bounded 8-bit Y, YA, RGB and RGBA samples, checked CRCs and exact stored output size on JS. |
| [GzipWriter](../../stdlib/compress/gzip.rs.wvl) ordinary, validHeader, encodedSize, fits, encodeHeader and encode | [Go gzip metadata](https://github.com/golang/go/blob/go1.26.5/src/compress/gzip/gzip.go#L93-L188), [trailer](https://github.com/golang/go/blob/go1.26.5/src/compress/gzip/gzip.go#L228-L250) and [reader](https://github.com/golang/go/blob/go1.26.5/src/compress/gzip/gunzip.go#L141-L273) | One stored member with a 1 MiB input limit, optional Latin-1 fields and explicit output budget. |
| Archive.gunzip and gzipDeclaredSize | [Go gzip reader](https://github.com/golang/go/blob/go1.26.5/src/compress/gzip/gunzip.go#L133-L285), [truncation and multistream tests](https://github.com/golang/go/blob/go1.26.5/src/compress/gzip/gunzip_test.go#L480-L572) and [RFC 1952](https://www.rfc-editor.org/rfc/rfc1952#section-2.3.1) | Decode one bounded gzip member on JS. No concatenation, trailing bytes, compression or archive extraction. |
| [TarWriter](../../stdlib/encoding/tar_writer.rs.wvl) prefixLength, encodedSize, fits and encode | [Go USTAR header](https://github.com/golang/go/blob/go1.26.5/src/archive/tar/writer.go#L113-L130), [path split](https://github.com/golang/go/blob/go1.26.5/src/archive/tar/writer.go#L454-L472) and [checksum](https://github.com/golang/go/blob/go1.26.5/src/archive/tar/format.go#L205-L244) | Deterministic regular-file archive with an explicit timestamp, exact output budget and 1 MiB ceiling. |
| [Tar](../../stdlib/encoding/tar.rs.wvl) inspect and Archive.memberPath | [Go USTAR reader](https://github.com/golang/go/blob/go1.26.5/src/archive/tar/reader.go#L355-L430), [header checks](https://github.com/golang/go/blob/go1.26.5/src/archive/tar/format.go#L178-L253), [truncation tests](https://github.com/golang/go/blob/go1.26.5/src/archive/tar/reader_test.go#L793-L911) | Read-only regular files with checked byte windows and POSIX permission bits on JS. No filesystem extraction, links, extended headers or other tar formats. |
| [StructuredLog](../../stdlib/log/record.rs.wvl) levelText, enabled, event, attributes and render | Go log/slog [levels](https://github.com/golang/go/blob/go1.26.5/src/log/slog/level.go#L43-L84), [JSONHandler](https://github.com/golang/go/blob/go1.26.5/src/log/slog/json_handler.go#L30-L91) and [ReplaceAttr](https://github.com/golang/go/blob/go1.26.5/src/log/slog/handler.go#L135-L175) | JS JSON Lines for typed scalar attributes, explicit visibility and grant-backed delivery. |
| [JsonMarshal](../../stdlib/encoding/json_marshal.rs.wvl) put, marshal and JsonWrite.quoteHTML | [Go Marshal](https://github.com/golang/go/blob/go1.26.5/src/encoding/json/encode.go#L205-L221), [map ordering](https://github.com/golang/go/blob/go1.26.5/src/encoding/json/encode.go#L765-L808) and [string escaping](https://github.com/golang/go/blob/go1.26.5/src/encoding/json/encode.go#L999-L1055) | Nested typed values on JS. String keys must be unique. Integer and decimal tokens preserve precision. |
| [JsonFormat](../../stdlib/encoding/json_format.rs.wvl) compact, indent, validJson | [Go Compact and Indent](https://github.com/golang/go/blob/go1.26.5/src/encoding/json/indent.go#L39-L188) and [scanner tests](https://github.com/golang/go/blob/go1.26.5/src/encoding/json/scanner_test.go#L31-L128) | Strict scalar JSON over a ByteView on JS. Preserve token bytes and duplicate keys. Limit output bytes and nesting. |
| [JsonObject](../../stdlib/encoding/json_object.rs.wvl) parse, occurrences, rawValue and lookup | [Go map assignment](https://github.com/golang/go/blob/go1.26.5/src/encoding/json/decode.go#L765-L816), [RawMessage.UnmarshalJSON](https://github.com/golang/go/blob/go1.26.5/src/encoding/json/stream.go#L259-L279) and [null test](https://github.com/golang/go/blob/go1.26.5/src/encoding/json/decode_test.go#L2256-L2260) | Case-sensitive top-level string names, last value wins. An explicit strict mode rejects duplicate members. |
| [JsonDecoder](../../stdlib/encoding/json_decoder.rs.wvl) decodeAt, ready, exhausted, inputOffset | [Go Decode](https://github.com/golang/go/blob/go1.26.5/src/encoding/json/stream.go#L51-L149), [InputOffset](https://github.com/golang/go/blob/go1.26.5/src/encoding/json/stream.go#L507-L515) and [RawMessage](https://pkg.go.dev/encoding/json#RawMessage) | Bounded multi-value iteration over byte windows. Preserve raw spans and require valid Unicode scalars. |
| [GrantJson](../../stdlib/encoding/grant_json.rs.wvl) begin and advance | [Go Decoder buffered reads](https://github.com/golang/go/blob/go1.26.5/src/encoding/json/stream.go#L87-L170), [RawMessage](https://pkg.go.dev/encoding/json#RawMessage) and [Compact](https://pkg.go.dev/encoding/json#Compact) | Caller-owned Reader, separate value and input limits, checked read-ahead, byte offsets and delivery. |
| [JsonLines](../../stdlib/encoding/json_lines.rs.wvl) begin, advance, ready, done, copyLines | [JSON Lines](https://jsonlines.org/), [Go ScanLines](https://pkg.go.dev/bufio#ScanLines) and [Compact](https://pkg.go.dev/encoding/json#Compact) | Bounded one-value-per-line reads on JS using the same strict scalar checks as JsonFormat. |
| [CopyPlan](../../stdlib/io/copy.rs.wvl) begin, request, advance and [GrantCopy](../../stdlib/io/grant_copy.rs.wvl) copyN | [Go io.CopyN](https://github.com/golang/go/blob/go1.26.5/src/io/io.go#L356-L376), [transfer loop](https://github.com/golang/go/blob/go1.26.5/src/io/io.go#L405-L453) and [tests](https://github.com/golang/go/blob/go1.26.5/src/io/io_test.go#L215-L247) | Copy up to a specified number of bytes with a 32 KiB transfer buffer and an explicit early EOF result. |
| [GrantFile](../../stdlib/io/file.rs.wvl) readAt with ReadBlock.windowError and indexed | [Go os.File.ReadAt](https://github.com/golang/go/blob/go1.26.5/src/os/file.go#L148-L174), [offset tests](https://github.com/golang/go/blob/go1.26.5/src/os/os_test.go#L2055-L2120) and [EOF test](https://github.com/golang/go/blob/go1.26.5/src/os/os_test.go#L2693-L2718) | Independent bounded reads on directory grants, implemented by opening a cursor and discarding the prefix. |
| [ReadBlock](../../stdlib/io/read.rs.wvl) minimum, exact, bounded and [GrantRead](../../stdlib/io/grant_read.rs.wvl) readAtLeast, readFull, readBounded | [Go io.ReadFull and ReadAtLeast](https://github.com/golang/go/blob/go1.26.5/src/io/io.go#L321-L354), [tests](https://github.com/golang/go/blob/go1.26.5/src/io/io_test.go#L252-L324) and [LimitReader](https://pkg.go.dev/io#LimitReader) | Exact, minimum and whole-document reads on JS. The granted versions handle repeated short transfers. |
| [Bufio](../../stdlib/io/bufio.rs.wvl) scanBytes and scanLines, [GrantLines](../../stdlib/io/lines.rs.wvl) lines, nextLine, hasLine, token, inputOffset, issue | [Go split functions](https://github.com/golang/go/blob/go1.26.5/src/bufio/scan.go#L292-L371), [Scanner](https://pkg.go.dev/bufio#Scanner) and [line tests](https://github.com/golang/go/blob/go1.26.5/src/bufio/scan_test.go#L175-L310) | Split raw bytes on JS. Read bounded lines using a named Reader and preserve unread bytes across transfers. |
| [ByteView](../../stdlib/encoding/byte_view.rs.wvl) u16be, i16be, u32be, i32be, u64be, i64be and their le variants | [Go ByteOrder](https://pkg.go.dev/encoding/binary#ByteOrder), [readers](https://github.com/golang/go/blob/go1.26.5/src/encoding/binary/binary.go#L69-L206) and [tests](https://github.com/golang/go/blob/go1.26.5/src/encoding/binary/binary_test.go#L589-L630) | Read signed or unsigned words from a bounded byte view on JS. Unsigned 64-bit values retain both 32-bit halves. |
| ByteView.equal, compare, index, lastIndex, indexByte, lastIndexByte, hasPrefix, hasSuffix | [Go bytes.Compare](https://pkg.go.dev/bytes#Compare), [search tests](https://github.com/golang/go/blob/go1.26.5/src/bytes/bytes_test.go#L308-L378) and [prefix checks](https://github.com/golang/go/blob/go1.26.5/src/bytes/bytes.go#L594-L603) | Unsigned lexical order and raw byte searches relative to a view, even with invalid UTF-8. |
| [HttpRoutes](../../stdlib/net/routes.rs.wvl) register, dispatch, pathValue | [Go ServeMux](https://github.com/golang/go/blob/go1.26.5/src/net/http/server.go#L2480-L2575), [pattern specificity](https://github.com/golang/go/blob/go1.26.5/src/net/http/pattern.go#L219-L305) and [conflict tests](https://github.com/golang/go/blob/go1.26.5/src/net/http/pattern_test.go#L358-L420) | Immutable method and path dispatch for exact, fixed-depth local routes on JS. |
| [MediaType](../../stdlib/net/media.rs.wvl) parse, name, issue, count, get, has, jsonQuality | [Go ParseMediaType](https://github.com/golang/go/blob/go1.26.5/src/mime/mediatype.go#L142-L191), [quoted values](https://github.com/golang/go/blob/go1.26.5/src/mime/mediatype.go#L261-L346) and [parser tests](https://github.com/golang/go/blob/go1.26.5/src/mime/mediatype_test.go#L383-L502) | Type/subtype and ordinary parameters plus a JSON preference policy. |
| [ProblemRead](../../stdlib/net/problem_read.rs.wvl) decode, receive and fromIndex | Go [StatusText](https://github.com/golang/go/blob/go1.26.5/src/net/http/status.go#L81-L214), [JSON decoder tokens](https://github.com/golang/go/blob/go1.26.5/src/encoding/json/stream.go#L370-L460) and [Unmarshal](https://pkg.go.dev/encoding/json#Unmarshal) | Validate the exact about:blank profile, including the transport status when provided. |
| [HttpProblem](../../stdlib/net/problem.rs.wvl) statusText and prepare | [Go StatusText](https://github.com/golang/go/blob/go1.26.5/src/net/http/status.go#L79-L209), [RFC 9457](https://www.rfc-editor.org/rfc/rfc9457.html#section-4.2.1) and [Go JSON](https://github.com/golang/go/blob/go1.26.5/src/encoding/json/encode.go#L158-L183) | Recognized HTTP status phrases, bounded about:blank JSON error bodies and matching transport status on JS. |
| [SqlScan](../../stdlib/database/scan.rs.wvl) scan, isValid and isNull | Go database/sql [NullString and NullInt64](https://github.com/golang/go/blob/go1.26.5/src/database/sql/sql.go#L194-L241), [NullBool](https://github.com/golang/go/blob/go1.26.5/src/database/sql/sql.go#L352-L376), [SQLite IS NULL](https://sqlite.org/lang_expr.html#binaryops) | Text and NULL inputs with explicit null markers, signed decimal and Boolean scans on JS. |
| [LocalRoute](../../stdlib/net/local_route.rs.wvl) resolve, href, segment, part and [RouteHistory](../../stdlib/net/route_history.rs.wvl) pushRoute, replaceRoute | [Go ResolveReference](https://github.com/golang/go/blob/go1.26.5/src/net/url/url.go#L1025-L1144), [tests](https://github.com/golang/go/blob/go1.26.5/src/net/url/url_test.go#L1200-L1355), [RFC 3986](https://www.rfc-editor.org/rfc/rfc3986#section-5.2) and [WHATWG paths](https://url.spec.whatwg.org/#url-path-segment) | Resolve restricted local routes and apply browser history updates on JS. |
| [UrlQuery](../../stdlib/net/query.rs.wvl) parseQuery, fromSearch, get, has, all, keys, add, set, del, encode, search | [Go Values and ParseQuery](https://github.com/golang/go/blob/go1.26.5/src/net/url/url.go#L885-L1020) and [query tests](https://github.com/golang/go/blob/go1.26.5/src/net/url/url_test.go#L1511-L1587) | Immutable query settings and canonical links, preserving duplicate values on JS. |
| [ContentType](../../stdlib/net/content_type.rs.wvl) detect and [GrantContent](../../stdlib/net/grant_content.rs.wvl) inspect | [Go DetectContentType](https://github.com/golang/go/blob/go1.26.5/src/net/http/sniff.go#L12-L304), [tests](https://github.com/golang/go/blob/go1.26.5/src/net/http/sniff_test.go#L19-L90) and [WHATWG signatures](https://mimesniff.spec.whatwg.org/#matching-a-mime-type-pattern) | Advisory MIME type from a window or Reader grant on JS. |
| [BinaryBase64](../../stdlib/encoding/binary_base64.rs.wvl) standard, urlSafe, encodedLen, decodedLen, scan, encode, decode | [Go encoding schemes](https://github.com/golang/go/blob/go1.26.5/src/encoding/base64/base64.go#L107-L152), [decoder](https://github.com/golang/go/blob/go1.26.5/src/encoding/base64/base64.go#L302-L423) and [tests](https://github.com/golang/go/blob/go1.26.5/src/encoding/base64/base64_test.go#L218-L396) | Bounded binary windows with separate standard and URL alphabets. |
| [BinaryHex](../../stdlib/encoding/binary_hex.rs.wvl) scan, encode, decode, decodePrefix, encodedLen, decodedLen | [Go byte encoding](https://github.com/golang/go/blob/go1.26.5/src/encoding/hex/hex.go#L39-L124) and [error tests](https://github.com/golang/go/blob/go1.26.5/src/encoding/hex/hex_test.go#L30-L126) | Raw ByteView inputs, lowercase output, mixed case decoding and a diagnostic prefix mode on JS. |
| [BinaryFixed](../../stdlib/encoding/fixed.rs.wvl) validWidth, canPut, wireByte, pack, appendWord, append, put | [Go little endian](https://github.com/golang/go/blob/go1.26.5/src/encoding/binary/binary.go#L75-L146) and [big endian](https://github.com/golang/go/blob/go1.26.5/src/encoding/binary/binary.go#L161-L232) | Emit the low 16, 32 or 64 bits. Immutable updates require an entire destination window. |
| [BinaryVarint](../../stdlib/encoding/varint.rs.wvl) uvarint, varint, readUnsigned, readSigned, value, consumed, putUvarint, putVarint, appendUvarint, appendVarint | [Go Uvarint](https://pkg.go.dev/encoding/binary#Uvarint) and [overflow tests](https://github.com/golang/go/blob/go1.26.5/src/encoding/binary/varint_test.go#L121-L234) | Bounded ByteView decoding, new byte strings and buffer appends on JS. The signed form uses ZigZag. |
| [VarintWord](../../stdlib/math/varword.rs.wvl) zigZag, unzigZag, unsignedWidth, signedWidth, unsignedByte, signedByte, addGroup | [Go binary varint encoding](https://pkg.go.dev/encoding/binary#AppendVarint) and [tests](https://github.com/golang/go/blob/go1.26.5/src/encoding/binary/varint_test.go#L101-L145) | Enumerate encoded bytes or rebuild a 64-bit word from checked groups on all nine targets. |
| [PortableBits](../../stdlib/math/bits.rs.wvl) LeadingZeros, TrailingZeros, Len, OnesCount | [Go bit counts](https://github.com/golang/go/blob/go1.26.5/src/math/bits/bits_test.go#L21-L336) and [length](https://github.com/golang/go/blob/go1.26.5/src/math/bits/bits_test.go#L657-L714) | 8, 16, 32 and 64-bit suffixes match GoBits. Both zero counts return the width for zero. |
| RotateLeft, Reverse, ReverseBytes | [Go word permutations](https://github.com/golang/go/blob/go1.26.5/src/math/bits/bits_test.go#L337-L656) | Rotation distances are signed modulo the width. ReverseBytes has 16, 32 and 64-bit forms. |
| [WordArithmetic](../../stdlib/math/words.rs.wvl) Sum, Carry, Diff, Borrow | [Go Add and Sub](https://github.com/golang/go/blob/go1.26.5/src/math/bits/bits_test.go#L749-L808) | Separate 32 and 64-bit results. Carry and borrow inputs must be zero or one. |
| MulHigh, MulLow, Quotient, Rem | [Go wide products and division](https://github.com/golang/go/blob/go1.26.5/src/math/bits/bits_test.go#L966-L1158) | Return the requested half of a double-width product. Quotient requires the unsigned upper word below the divisor. Rem accepts any upper word and a nonzero divisor. |
| [Base64](../../stdlib/encoding/base64.rs.wvl) encode, encodeHex, valid, validText, decodeHex, decodeText | [Go Base64 tests](https://github.com/golang/go/blob/go1.26.5/src/encoding/base64/base64_test.go#L155-L265) and [RFC 4648](https://www.rfc-editor.org/rfc/rfc4648#section-4) | Standard and URL alphabets, padded and raw modes. Strict decoding checks unused trailing bits. Both modes ignore CR and LF. |
| [FileGlob](../../stdlib/path/glob.rs.wvl) compileGlob, accepts, matchesFile, validGlob and [GrantGlob](../../stdlib/path/grant_glob.rs.wvl) glob | [Go fs.Glob](https://github.com/golang/go/blob/go1.26.5/src/io/fs/glob.go#L20-L123) and [tests](https://github.com/golang/go/blob/go1.26.5/src/io/fs/glob_test.go#L27-L59) | Component matching and ordered, bounded regular-file results for an existing directory grant on JS. |
| [SlashMatch](../../stdlib/path/match.rs.wvl) validPattern, matches, matchesScalars | [Go path.Match](https://github.com/golang/go/blob/go1.26.5/src/path/match.go#L14-L88) and [tests](https://github.com/golang/go/blob/go1.26.5/src/path/match_test.go#L19-L83) | Whole-path matching. Use validPattern to distinguish malformed syntax from a valid mismatch. Both return false from the matching functions. |
| [FloatParse](../../stdlib/text/float.rs.wvl) floatStatus, validFloat, parseFloatBits | [XGo Float](https://github.com/goplus/gogen/blob/v1.26.7/builtin.go#L893-L902), [Go ParseFloat](https://pkg.go.dev/strconv#ParseFloat), [Go tests](https://github.com/golang/go/blob/go1.26.5/src/internal/strconv/atof_test.go#L212-L322) | Decimal and hexadecimal binary64 conversion. Result is a signed Int carrying the IEEE 754 word. Inputs are limited to 1,024 scalar positions. |
| formatFloatBits | [XGo float64.String](https://github.com/goplus/gogen/blob/v1.26.7/builtin.go#L865-L869), [Go FormatFloat](https://pkg.go.dev/strconv#FormatFloat) and [Go formatting tests](https://github.com/golang/go/blob/go1.26.5/src/internal/strconv/ftoa_test.go#L110-L132) | Shortest general format only, equivalent to `FormatFloat(value, 'g', -1, 64)`. Takes the signed Int word directly. |
| [DurationText](../../stdlib/time/duration_text.rs.wvl) durationText, validExact, parseExact and timeoutMs | [Go Duration.String](https://github.com/golang/go/blob/go1.26.5/src/time/time.go#L942-L1050), [ParseDuration](https://github.com/golang/go/blob/go1.26.5/src/time/format.go#L1621-L1725) and [round-trip tests](https://github.com/golang/go/blob/go1.26.5/src/time/time_test.go#L1007-L1074) | Exact signed duration formatting. Input accepts at most 128 scalars, with explicit per-unit precision limits. |
| [Duration](../../stdlib/time/duration.rs.wvl) roundTo, truncate, absolute, microseconds and milliseconds | [Go integer conversions](https://github.com/golang/go/blob/go1.26.5/src/time/time.go#L1071-L1078), [rounding and absolute value](https://github.com/golang/go/blob/go1.26.5/src/time/time.go#L1107-L1168) | Signed 64-bit nanoseconds on all nine targets. Extra Wavelet adapters enforce the pool and worker contracts. |
| [WideArithmetic](../../stdlib/math/wide.rs.wvl) high and low add, subtract and multiply, signed and unsigned comparisons and overflow | XGo [uint128](https://github.com/qiniu/x/blob/v1.19.3/xgo/ng/uint128.go#L473-L500) and [int128](https://github.com/qiniu/x/blob/v1.19.3/xgo/ng/int128.go#L348-L384), [unsigned product](https://github.com/qiniu/x/blob/v1.19.3/xgo/ng/uint128.go#L605-L609), [signed product](https://github.com/qiniu/x/blob/v1.19.3/xgo/ng/int128.go#L659-L664), [unsigned order](https://github.com/qiniu/x/blob/v1.19.3/xgo/ng/uint128.go#L374-L385) and [signed order](https://github.com/qiniu/x/blob/v1.19.3/xgo/ng/int128.go#L447-L460) | Two Int words encode a 128-bit residue. Separate flags test exact representability. |
| [PcgBinary](../../stdlib/math/pcg_binary.rs.wvl) marshalBinary, appendBinary, unmarshalBinary, readCheckpoint | [Go PCG binary methods](https://github.com/golang/go/blob/go1.26.5/src/math/rand/v2/pcg.go#L31-L62) | JS binary checkpoints and exact restore. Rejected frames retain both prior words. |
| [Pcg](../../stdlib/math/pcg.rs.wvl) nextHigh, nextLow, uint64, advanceHigh, advanceLow, int64n, drawCount | [Go PCG](https://github.com/golang/go/blob/go1.26.5/src/math/rand/v2/pcg.go#L18-L105) and [Int64N rejection](https://github.com/golang/go/blob/go1.26.5/src/math/rand/v2/rand.go#L63-L128) | Advance a two-word state and replay bounded draws on all nine targets. |
| [Calendar](../../stdlib/time/calendar.rs.wvl) dayIndex, calendarYear, calendarMonth, monthDay, yearDay, weekday | [Go Date](https://github.com/golang/go/blob/go1.26.5/src/time/time.go#L1722-L1790), [calendar fields](https://github.com/golang/go/blob/go1.26.5/src/time/time.go#L810-L918) and [month lengths](https://github.com/golang/go/blob/go1.26.5/src/time/time.go#L1289-L1301) | Gregorian civil dates for years 0000 through 9999 on nine scalar targets. |
| [Rfc3339](../../stdlib/time/rfc3339.rs.wvl) format, formatNano, unixSeconds, nanosecond, offsetMinutes and normalize | [RFC 3339](https://www.rfc-editor.org/rfc/rfc3339#section-5.6), [Go formatting](https://github.com/golang/go/blob/go1.26.5/src/time/format_rfc3339.go#L18-L80) and [parsing](https://github.com/golang/go/blob/go1.26.5/src/time/format_rfc3339.go#L82-L154) | Exact fixed offsets, dates and fractional seconds on the six Text profiles. |
| [IntRange](../../stdlib/math/range.rs.wvl) canRange, rangeLength, rangeHas, rangeAt | [XGo registration](https://github.com/goplus/xgo/blob/80e3d6a1446e7d7715b4aa66e08684463747df8b/cl/builtin.go#L71-L79) and [pinned implementation](https://github.com/qiniu/x/blob/v1.19.3/xgo/range.go#L25-L56) | Signed 64-bit first value, exclusive stop, nonzero step. Count must fit a nonnegative Int. |
| [RangeCursor](../../stdlib/math/cursor.rs.wvl) newRange, more, current, remaining, advance | [XGo enumeration](https://github.com/qiniu/x/blob/v1.19.3/xgo/range.go#L33-L56) | Immutable positions over IntRange on JS. Advance is a no-op at the end. |
| [Csv](../../stdlib/encoding/csv.rs.wvl) readAll, problem, badRecord, records, validSeparator | [Go CSV Reader](https://pkg.go.dev/encoding/csv#Reader), [Go reader tests](https://github.com/golang/go/blob/go1.26.5/src/encoding/csv/reader_test.go#L26-L140) | Strict whole-text records with configurable field count, Unicode separator and line ending normalization. |
| openCsv, available, row, next, atEnd, issue, inputOffset | [Go Reader.Read](https://pkg.go.dev/encoding/csv#Reader.Read) and [InputOffset](https://pkg.go.dev/encoding/csv#Reader.InputOffset) | Immutable position over text. Read one record at a time and retain the original byte offset, including CRLF. |
| fieldLine, fieldColumn | [Go FieldPos](https://pkg.go.dev/encoding/csv#Reader.FieldPos) | Locate the start of a zero-based field on a one-based physical line and UTF-8 byte column. |
| writeRecord, writeAll | [Go CSV Writer](https://pkg.go.dev/encoding/csv#Writer), [Go writer tests](https://github.com/golang/go/blob/go1.26.5/src/encoding/csv/writer_test.go#L14-L76) | Write immutable vectors with configurable separator, doubled quotes and LF or CRLF. |
| [IntOrder](../../stdlib/math/int_order.rs.wvl) collect, sorted, isSorted, index, lowerBound, upperBound, binarySearch, member | [Go Sort and IsSorted](https://github.com/golang/go/blob/go1.26.5/src/slices/sort.go#L14-L52), [BinarySearch](https://github.com/golang/go/blob/go1.26.5/src/slices/sort.go#L122-L144), [sort.Search](https://github.com/golang/go/blob/go1.26.5/src/sort/search.go#L58-L73) and [large slice tests](https://github.com/golang/go/blob/go1.26.5/src/slices/sort_test.go#L22-L74) | Signed 64-bit immutable vectors on JS with both duplicate boundaries. |
| [TextOrder](../../stdlib/text/order.rs.wvl) sorted, sortedStableFunc, isSorted, isSortedFunc, compact, compactFunc | [Go stable sort](https://pkg.go.dev/slices#SortStableFunc), [Go compaction tests](https://github.com/golang/go/blob/go1.26.5/src/slices/slices_test.go#L785-L844) | Immutable TextList.Pieces on JS. Stable sorting and first-of-run compaction with either scalar order or caller-supplied functions. |
| index, indexFunc, lowerBound, member | [Go binary search tests](https://github.com/golang/go/blob/go1.26.5/src/slices/sort_test.go#L284-L361), [custom comparator](https://pkg.go.dev/slices#BinarySearchFunc) | Check ordering once, then return either the first insertion position or whether the key is present. |
| [TextSlice](../../stdlib/text/slice.rs.wvl) fromVector, length, capacity, canSlice, fullSlice, reslice, clip, item, values | [Go slice expressions](https://go.dev/ref/spec#Slice_expressions), [length and capacity](https://go.dev/ref/spec#Length_and_capacity), [Clip tests](https://github.com/golang/go/blob/go1.26.5/src/slices/slices_test.go#L975-L997) | Immutable view over an explicit backing vector. JS vector profile. Two indices preserve spare capacity. Three indices constrain reslicing. |

The balanced search avoids one call frame per character. Comparison and
substring search allocate intermediate slices. Repetitive long patterns
can take quadratic time. TextSearch itself does no case folding.

### ZIP data descriptors

Go's ZIP writer uses bit 3 and puts sizes and CRC-32 after the compressed
bytes. Call `Archive.unpackDescriptors(v, maxEntries, maxBytes)` for these
files. The existing `stored` and `unpack` readers retain their earlier
flag checks. The new reader expects zero local sizes and CRC when bit 3
is set. It checks the trailing descriptor against the central directory
and checks decoded content separately. A malformed entry invalidates
the whole result.

The [Go interoperability checks](../../tests/library/oracle/archive.go)
generate 21 valid layouts, including empty members, Store, DEFLATE,
two-file archives, optional UTF-8 flags and omitted markers at either
member. Go opens the variants and supplies expected names and bytes.
The test also requires strict rejection of altered fields, truncation,
duplicates, unsafe names and exhausted budgets. Wavelet checks both
descriptor sizes even though Go's reader ignores those fields.
[LawSpec](../../tests/library/encoding/archive.lawspec) checks the pure
descriptor predicate. The [Wavelet program](../../tests/library/encoding/archive.rs.wvl)
exercises complete archive decoding with State. See
[map archive limits](../encoding.md#open-the-archive).

### Writing stored ZIP files

[Archive.packStored](../encoding.md#write-a-stored-bundle) writes an
ordered list of byte views into one ZIP32 Store archive. The pure
`storedSize` plan checks the same names, windows and byte limits before
any CRC calculation. Each member contributes its length plus 76 bytes
and twice its ASCII name length. The end record always adds 22 bytes.

The [Go oracle](../../tests/library/oracle/archive.go) uses
`zip.Writer.CreateRaw` with precomputed sizes, CRCs and metadata to compare
the exact bytes for the empty archive and 24 two-file archives. The first
entry uses a nonzero view offset. The second is empty. Other checks cover
malformed names, duplicate entries, excessive counts, a one-byte shortfall
and re-reading the contents. A mutation removes the second copy of the
name from the budget and must fail its named law.

The [Wavelet bundler](../../tests/library/encoding/bundle.rs.wvl) takes one
directory grant and opens a writer only after all input files pass the
checks. The default suite builds a five-file catalog from the Go inventory
and XGo tables twice, compares the two files and supplies an overlong
last input. The optional Natural Earth run also bundles the original
geometry and index. A [Go reader](../../tests/library/encoding/bundle.go)
opens the actual Wavelet output and compares the manifest, offsets, mode,
time and all payload bytes against the granted directory.

This profile serves data bundles. Wavelet's beta.12 release ZIP contains
216 explicit directories, two launcher symlinks, 67 regular executables,
multiple timestamps and 914 compressed members across 1,147 entries.
The directory grant exposes file bytes without the required metadata.
Release packaging continues to use its existing ZIP tool.

### Incremental CRC-32

`Archive.crc32(v)` still computes the ZIP checksum. To feed multiple
windows use `crc32Update(previous, polynomial, v)`. Start with zero and
pass each result to the next call using the same reflected polynomial.
The result equals the checksum of the concatenated input. Empty valid
windows preserve the previous value. An invalid window or either argument
outside 0 through 4,294,967,295 yields −1, including for an empty input.

`crc32IEEE()`, `crc32Castagnoli()` and `crc32Koopman()` give Go's
three named polynomials. Arbitrary reflected 32-bit values work too.
Each nonempty public update constructs its own byte table. Small chunks
pay that construction cost repeatedly. ZIP packing and decoding share
one table across members. The portable XOR operation uses a 16 by 16
lookup on successive nibbles. This implementation uses no host bit
operations. A CRC can detect accidental changes. It cannot identify a
sender or prove authenticity.

The [Go comparisons](../../tests/library/oracle/archive.go) exercise
seven polynomials, nonzero starting states, invalid signed values,
view offsets, empty input, randomized splits and every split of the
256-byte sequence containing each possible octet in order. A mutation
that ignores the previous checksum must fail the split-update law.

The [Wavelet grant reader](../../tests/library/encoding/checksums.rs.wvl)
updates three checksums in 4,096-byte chunks and reads at most one byte
beyond a 120,000-byte limit to detect overflow. The gate compares each
digest with [Go's whole-file check](../../tests/library/encoding/bundle.go)
on the catalog, empty input, a full chunk, a partial second chunk, the
exact budget and the optional map bundle. It also checks that an oversized
input fails and every reader closes explicitly.

### Bounded zlib streams

[Zlib](../encoding.md#read-and-write-zlib-streams) shares the existing
Archive DEFLATE implementation. ZIP and gzip retain their exact length
check. For a zlib payload the reader enforces the output budget while
interpreting each literal and back reference. Only a completed stream
consuming all bytes before its checksum is eligible for release.
A successful prefix is discarded on failure.

The [oracle](../../tests/library/oracle/zlib.go) compares five encoder
levels and all 256 flag bytes. It checks streaming Adler-32 at separate
byte offsets, dictionary rejection, truncated inputs, malformed blocks,
changed checksums and byte budgets. Go readers can leave bytes to the
caller after one stream. Both Wavelet readers reject trailing input.
`decode` requires a full 32 KiB window. `decodeWindowed` accepts each
[RFC 1950 window](https://www.rfc-editor.org/rfc/rfc1950#section-2.2)
and checks every DEFLATE backward distance against it. The oracle
validates all 2,048 combinations of supported compression method bytes
and flag bytes. It emits a stored block followed by a fixed Huffman
copy exactly at each limit and, where representable, one byte beyond.
Go's DEFLATE reader accepts those larger distances up to 32 KiB.
Wavelet rejects them under a smaller advertised window, then accepts
the same data under a full-window header. A negative control removes
that check and requires detection of a distance overrun.

The [round-trip runner](../../tests/library/compress/zlib/check.go) sends
the checked-in Archive source and payloads spanning the 65,535-byte
block boundary through the installed Go writer and the Wavelet reader.
It then checks the Wavelet stored-block writer with the Go reader.
The default check runs offline as part of `tests/library/check.sh`.
Set `WVL_LIBRARY_ZLIB_LARGE=1` for the 1 MiB boundary case.

### PNG sample checks

[Png](../encoding.md#png-sample-data) shares the bounded zlib reader
and Archive CRC-32. The [Go oracle](../../tests/library/oracle/png.go)
uses arbitrary residual bytes across the five filters and all four
supported layouts. Go supplies the reconstructed samples. It repeats
the comparison with IDAT splits inside the zlib header and checksum,
then exercises every truncated prefix and every single-byte mutation
of a small file. Extra controls cover a missing IEND, a second IHDR,
misplaced records, excess data, unsupported chunks and sample budgets.

The [interoperability runner](../../tests/library/image/png/check.go)
decodes images made by Go and checks the Wavelet writer with Go.
The default gate generates grayscale, RGB and RGBA inputs offline,
including zero and partial alpha. Set `WVL_LIBRARY_PNG_CORPUS=1` to
also read [20 files](https://github.com/golang/go/tree/go1.26.5/src/image/png/testdata)
from an installed Go 1.26.5 source tree under `$(go env GOROOT)`.
Eleven supported files supply 800,784 samples for exact comparisons.
Six [PngSuite files](https://github.com/golang/go/tree/go1.26.5/src/image/png/testdata/pngsuite)
use smaller zlib windows and include grayscale with alpha.
Four damaged images fail in both readers. Wavelet refuses five other
files for unsupported features. This includes
[Go's recoverable palette case](https://github.com/golang/go/blob/go1.26.5/src/image/png/reader_test.go#L581-L600).
The Wavelet writer preserves sample values and omits ancillary data.

```sh
WVL_LIBRARY_PNG_CORPUS=1 bash tests/library/check.sh /absolute/path/to/wvl
```

### Reading a gzip package

[Archive.gunzip](../encoding.md#read-a-single-gzip-member) validates one
complete member and returns its uncompressed bytes. The reader checks
reserved bits, optional fields, DEFLATE stream boundaries, the declared
size and both checksums when present. The [Go comparisons](../../tests/library/oracle/gzip.go)
use five compression levels and all 32 permitted flag combinations.
They exercise the 511-byte filename limit, altered metadata, a broken
CRC, every truncated prefix of one decorated member, insufficient budgets,
trailing data and concatenation. Go's default reader joins members.
The comparison uses `Multistream(false)` and requires an empty remainder.
Wavelet also rejects reserved flags, as required by RFC 1952.

The [offline package check](../../tests/library/encoding/gzip/check.sh)
builds a gzip fixture in Go from the four checked-in LawSpec npm files.
A [Wavelet reader](../../tests/library/encoding/gzip.rs.wvl) reads up to
32 KiB of input through a Reader grant. It opens the Writer only after
validating the entire result within 64 KiB. An [independent Go reader](../../tests/library/encoding/gzip/check.go)
compares all tar bytes, names, regular file types and executable bits.
The negative runs check for no output and no open grants on a truncated
file, two members, a damaged trailer and both size limits.

For the optional published package test, supply a local copy of
[goforgedev-lawspec-0.25.0-beta.12.tgz](https://github.com/goforgedev/wavelet/releases/download/v0.25.0-beta.12/goforgedev-lawspec-0.25.0-beta.12.tgz).
The script verifies the pinned SHA-256 digest using `shasum` before
decoding. The checked archive expands from 2,624 to 9,728 bytes.
The script never downloads, installs or executes a package. The main library suite
honors the same environment variable.

```sh
WVL_LIBRARY_LAWSPEC_TGZ=/path/to/goforgedev-lawspec-0.25.0-beta.12.tgz \
  bash tests/library/encoding/gzip/check.sh /absolute/path/to/wvl
```

### Writing a gzip package

[GzipWriter](../encoding.md#write-a-single-gzip-member) adds one
gzip envelope around the stored DEFLATE blocks also used by Zlib.
It preserves the uncompressed payload. Go's writer can choose different
block boundaries. The [direct checks](../../tests/library/oracle/gzip_writer.go)
compare the entire header and trailer against Go at NoCompression,
including the modification time, OS byte, binary extra field, Latin-1
names and comments, and the checksum. Both readers must accept the
chosen field lengths. Tests include 511 and 512 bytes for each label,
65,535 and 65,536 bytes for the extra field, embedded NUL, non-Latin-1
text, invalid timestamp and OS values, and exact or deficient budgets.

The same [offline script](../../tests/library/encoding/gzip/check.sh)
now passes a fully decoded local LawSpec tarball, and optionally the
pinned published one, to a [Wavelet writer](../../tests/library/encoding/gzip/store.rs.wvl).
Its Reader grant accepts up to 131,071 bytes. It replaces the gzip
metadata with known fields and retains every tar byte. Go reads the
new member to EOF, checks all metadata fields and compares package
names, contents and executable bits. Empty, one-byte, 65,535-byte,
65,536-byte and 131,071-byte payloads exercise one to three blocks.
For each case, an output budget short by one byte must produce neither
data nor a Writer grant. The script also checks grant closure and
refuses a 131,072-byte source before opening a writer.

Set `WVL_LIBRARY_GZIP_LARGE=1` in the JS library gate to include
the [1 MiB check](../../tests/library/compress/gzip/maximum.mjs).
Go must read all 17 stored blocks. Wavelet rejects a source one byte
larger and a budget one byte smaller.

```sh
WVL_LIBRARY_TARGETS=js WVL_LIBRARY_GZIP_LARGE=1 \
  bash tests/library/check.sh /absolute/path/to/wvl
```

### Inspecting USTAR files

[Tar.inspect](../encoding.md#inspect-ustar-regular-files) takes a ByteView,
a file count limit and a total payload budget. It returns a checked
listing of regular files or an error with no entries. The reader uses
`Archive.memberPath` on each name and optional prefix, then joins and
deduplicates the result. It preserves the input order and mode bits.
A file's data is a view of the uncompressed archive.

The [Go oracle](../../tests/library/oracle/tar.go) exercises both numeric
padding orders, nonzero view offsets, names occupying the full field,
the 155-byte prefix, empty files, block boundaries and extra zero
records. Unsupported kinds and malformed fields are tested after
recomputing the header sum to isolate the failing rule. Other checks
alter the second member, padding or terminator and require no partial
listing. The mutation checks remove the checksum comparison or ignore
the payload budget.

The [package reader](../../tests/library/encoding/gzip.rs.wvl) now
validates the tar stream before opening its output grant. The package
test compares each Wavelet path, mode, data offset and length with the
Go tar reader, in addition to comparing every uncompressed byte.
On the published package the single executable is `package/lawspec.cjs`
with mode 0755, byte offset 2,560 and length 779. The executable is
inspected as data only.

### Writing USTAR packages

[TarWriter](../encoding.md#write-ustar-regular-files) reuses the reader's
regular-file records and header checksum. The [Go comparison](../../tests/library/oracle/tar_writer.go)
checks complete bytes for the empty archive, files around 512-byte
boundaries, full-width names, long paths, timestamp extremes and 24
generated archives. The inputs use subwindows of binary buffers. An
invalid view, disallowed path, duplicate, mode over 0777, extra member
or short byte budget must fail with no output. The separate [limit
test](../../tests/library/encoding/tar_writer/limits.mjs) exercises the
same 1 MiB ceiling with a 1,047,040-byte file and with 2,046 empty
files. It checks the first and last data byte, every empty filename,
the two end records and rejections one byte or one member above the limit.

The [test package builder](../../tests/library/encoding/gzip/package.rs.wvl)
takes four named files under a directory grant. It writes `LICENSE`,
`lawspec.cjs`, `package.json` and `README.md` under `package/`, in
that order. The CLI has mode 0755 and the other files have mode 0644.
The source limit is 32 KiB per file and 64 KiB for the entire tar.
A successful assembly opens four readers and one output writer. An
oversized final input must leave no output grant open or file created.

The script checks two independent builds for identical gzip bytes and
compares every uncompressed byte with Go's USTAR writer at Unix time
zero. It also rebuilds both local and optional published archives from
their own decoded entries. The published beta.12 archive uses different
numeric field padding and timestamps. The [Go reader](../../tests/library/encoding/gzip/check.go)
compares the exact count, ordering, names, modes and every member byte
after reading the rebuilt archive. These tests leave release tooling
unchanged. Run the following, optionally setting
`WVL_LIBRARY_LAWSPEC_TGZ` as [above](#reading-a-gzip-package).

```sh
bash tests/library/encoding/gzip/check.sh /absolute/path/to/wvl
WVL_LIBRARY_GROUP=archives WVL_LIBRARY_TARGETS=js \
  bash tests/library/check.sh /absolute/path/to/wvl
```

### Structured logging

Use [StructuredLog](../../stdlib/log/record.rs.wvl) with JsonMarshal and
its dependencies. A policy sets the minimum level and maximum encoded
bytes per line, including LF. The [reply logger](../../tests/library/log/grant/audit.rs.wvl)
adds the trusted field names `index`, `empty` and `layers` to the
allowed set. The following example publishes the layer count and masks
the query text.

```rs
fn request(term: Text, count: Int) -> Line
{
    let p = allow(policy(0, 512), "layers");
    let e = intAttr(event(0, "query"), "layers", count);
    render(p, textAttr(e, "key", term), false)
}
```

Messages and field names must be trusted program text. Pass untrusted
data as attribute values only. Unlisted values become `[REDACTED]`.
Use `sensitive(e, key)` to insert a permanent mask without supplying any
secret. The policy affects rendering only. It does not erase the input.
Duplicate keys, more than 64 fields, or an oversized line fail without
returning partial text. The line limit ranges from 1 through 1,048,576.
A line with empty text and no error means the level filter skipped it.

The [Go oracle](../../tests/library/oracle/record.go) calls JSONHandler
with a zero record time and a single `props` group. It decodes with
UseNumber and re-encodes the response with Marshal. This retains integer
precision and normalizes key ordering and escape choices. Wavelet also
takes a cancellation flag before filtering. This explicit policy can
suppress records even when Go's handler would ignore context cancellation.
This profile excludes automatic timestamps, caller information, dynamic
values, nested groups and concurrent sinks.

[GrantLog](../../stdlib/log/grant.rs.wvl) writes one accepted line at a
time with `write_all`. Keep the Writer and pass the returned Delivery to
each call. Start with `startDelivery(maxBytes)` between 0 and 33,554,432.
A cancellation, line failure or total budget refusal stops the sequence.
Already accepted lines stay in the file. The caller closes the writer.
Counters assume a single cooperative caller threading the returned state.
The host still enforces grant budgets, revocation and exclusive creation.
A host or filesystem error can interrupt a write. The acknowledgement
counts successful calls without promising atomicity, synchronization to
disk, retry or recovery.

Run `bash tests/library/log/grant/check.sh /absolute/path/to/wvl` with
the matching compiler and Node 26. Set `WVL_LIBRARY_HTTP=1` for loopback.
The [grant test](../../tests/library/log/grant/check.go) uses 46 actual
responses across both server profiles, checks redactions and byte counts,
and forces one-byte transfers. Thirteen cases cover exact and short
budgets, filtering, malformed input, cancellation and the 64-reply cap
of the example. The script also rejects inactive and missing grants,
checks preservation of occupied output and catches a removed total
budget check.

Eight more cases exercise the audit header's optional `observed`
string. This is a caller-supplied batch timestamp. The [audit](../../tests/library/log/grant/audit.rs.wvl)
checks it with [Rfc3339](#fixed-offset-timestamps) before writing any
records. Omit the field for the original output. A valid timestamp
is normalized and appears as `props.observed` on every delivered
record. It counts against the line and delivery budgets.

Seven more cases check object decoding. Ordinary and escaped duplicate
names in a reply fail without writing its event.
An extra top-level object in an error reply is an unknown field.
A repeated setting fails before any event. Decimal, exponent and
overflowing integer spellings in the layer count fail. The audit uses
[`parseUnique`](#indexing-json-members) for both records and settings.

Eight cases exercise [ProblemRead](#read-http-problems). The 23 ordinary and 23 typed
replies must now produce byte-identical event streams. Both batches
also run as one input. Five malformed or mixed problem shapes must
stop before the bad event. A query with an explicit false error flag
keeps its previous behavior when the other query fields are complete.

Eight additional cases check the remaining routes. Both batches include
`/read/today` and `/read/%E6%96%87/A%3FB%23C`. The previous reader stopped
at the first of these paths after 13 events. The reader now sends a
`today` or `chapter` event with just the index. The Go check compares
the complete redacted bytes. Book and chapter names never enter the
log. The eight failures cover an unknown query field, a non-string
next link, a partial query, a mixed chapter and query, a string error
flag, false today, a numeric chapter and an extra setting. The reader
also checks types of hidden fields before masking. Incomplete or
extended records that once succeeded are now rejected. This changes
no grant interfaces or successful service response bytes.

Fourteen boundary cases bring the total to 58. A zero line limit used to
pass on an empty batch. A line limit above 1,048,576 could pass if the
threshold filtered every event. Validate all limits when reading the
header, before filtering or consuming replies. The tests include both
valid line limits, total size and cancellation bounds, negative layer
counts, a changed key case, a NUL suffix, a valid escaped key and an
escaped duplicate of a hidden name. They pass 9,007,199,254,740,993
and 9,223,372,036,854,775,807 through the granted writer. The oracle
uses [Int64](https://pkg.go.dev/log/slog#Int64) and
[UseNumber](https://github.com/golang/go/blob/go1.26.5/src/encoding/json/stream.go#L35-L39)
to retain these values during canonicalization.

The comparison uses [Go slog.Time](https://pkg.go.dev/log/slog#Time)
with JSONHandler on the same records, covering pre-epoch nanoseconds,
fixed offsets and UTC. An invalid date, null, an empty string and an
unknown offset all produce zero writes. This does not add a clock
provider, assert an observation time is truthful or change deadline
handling.

### Typed JSON replies

[JsonMarshal](../encoding.md#build-a-typed-json-reply) sorts object keys
by scalar value before quoting, equivalent to UTF-8 byte order for valid
scalar strings. Arrays keep input order. JsonWrite.quoteHTML uses short
escapes for backspace, tab, newline, form feed and carriage return. It
also escapes HTML-sensitive characters and the two JavaScript line
separators. The existing JsonWrite.quote policy remains unchanged.

The [differential](../../tests/library/oracle/json_marshal.go) compares
exact bytes with Go encoding/json.Marshal for every C0 control, keys
containing literal escape sequences, signed 64-bit extremes, nested
values and large decimal exponents. Each valid case also runs one
byte short. Duplicate keys, over-limit containers and malformed number
literals return an error without a prefix. A number must be nonempty.
Go's zero value for `json.Number` instead encodes the empty spelling
as 0. This profile excludes reflection, Go struct tags, custom methods,
arbitrary byte strings and automatic binary floating-point conversion.

### Formatting JSON data

[JsonFormat](../encoding.md#compact-or-indent-one-json-value) uses
JsonStream's token boundaries. It preserves the byte spelling of each
number or string, including escape choices and the order of repeated
keys. Compact drops leading and trailing whitespace. Indent drops
leading whitespace and copies the exact suffix after the final value.
It inserts the requested prefix at the start of each new output line
and repeats the indentation unit once per nesting level. Empty containers
stay on one line. Non-whitespace prefixes can produce display text that
is no longer valid JSON.

The [Go oracle](../../tests/library/oracle/json_format.go) covers four
styles, Unicode prefixes, byte budgets, shifted views, generated values,
all proper prefixes of a nested document, trailing data and Go's
10,000-container boundary. The installed Go 1.26.5 lexical scanner
accepts some inputs without valid Unicode scalars. The oracle separately
checks this behavior on invalid UTF-8 and unpaired surrogate escapes.
Wavelet rejects both and accepts valid surrogate pairs. No replacement
characters are introduced. Syntax failures and budget failures both
discard all output.

The [package check](../../tests/library/encoding/gzip/check.sh) reads the
`package/package.json` view directly from the USTAR listing. It compares
both the compact and indented representations against Go and refuses a
manifest containing two JSON values before acquiring an output grant.
This checks JSON syntax and formatting, without schema validation or
dependency resolution.

### Indexing JSON members

The [audit reader](../../tests/library/log/grant/audit.rs.wvl) used to
search for every name independently. Given `{"error":true,"error":false}`
it emitted a rejection based on the first value. Go decoding to a
`map[string]json.RawMessage` would retain the final `false`. The audit
now rejects this ambiguous event. Ordinary [JsonObject](../encoding.md#index-a-json-object)
lookup uses the final value. The original streaming `field` operation
still returns the first match.

The [Go oracle](../../tests/library/oracle/json_object.go) uses
[`Unmarshal`](https://pkg.go.dev/encoding/json#Unmarshal) for final
members and [Token](https://pkg.go.dev/encoding/json#Decoder.Token) for
occurrence counts. It compares wrapped byte windows, escaped duplicates,
supplementary characters, empty and NUL names, nested repeats, values
with large exponents, malformed middle members and depth boundaries.
In this profile non-object roots including null fail. Require Unicode
scalars even when Go accepts the original malformed bytes. Unique mode
rejects repeated names at the top level. Above 256 immediate members
or 1 MiB of input, fail without exposing a partial index.

Use `WVL_LIBRARY_GROUP=service` with the [runner](../../tests/library/check.sh).
The mutations lose a repeat count, permit a first duplicate,
accept integer-valued decimal tokens and skip unknown fields. The audit used to log a query for
`"layers":1e0`. Its reader now uses `signedInteger` for layer counts
and header settings. The [Go signed integer branch](https://github.com/golang/go/blob/go1.26.5/src/encoding/json/decode.go#L1002-L1009)
requires integer spelling and range. The oracle decodes into `*int64` to
distinguish null. It compares both signed boundaries, overflow, large
numbers beyond precise binary64, negative zero and powers of two.
Set `WVL_LIBRARY_JSON_LARGE=1` to include [exact and over-limit views](../../tests/library/encoding/json_object/limits.mjs)
on a 256 KiB stack. The grant tests above are separate from the table of
in-memory comparisons.

### Check exact JSON field sets

`JsonObject.matches(o, rules)` checks the immediate names and scalar
types in an index, including fields that the caller will discard.
The [Go oracle](../../tests/library/oracle/json_object.go) uses
[DisallowUnknownFields](https://github.com/golang/go/blob/go1.26.5/src/encoding/json/stream.go#L41-L44)
and typed pointers for 342 cases. The Go [decoder tests](https://github.com/golang/go/blob/go1.26.5/src/encoding/json/decode_test.go#L1455-L1471)
exercise unknown fields. Go permits case folding and repeated names.
The oracle uses decoder tokens to require exact names and unique
members, and explicitly rejects absent required fields and nulls.
Cases include optional false, explicit null, missing and unknown fields,
escaped names, large integers and decimals.

The [audit](../../tests/library/log/grant/audit.rs.wvl) checks distinct
field sets for the settings header, legacy errors, today, chapter and
query responses. The two path captures for chapters must be nonempty.
A query needs string fields `key`, `book`, `canonical`, `next` and
`sibling`, a nonnegative integer `layers` and a Boolean `empty`.
An optional `error` can be false. A true `error` stands alone.
[HTTP problems](#read-http-problems) have a separate decoder.

### Iterating JSON values

[JsonDecoder](../encoding.md#iterate-json-values) locates top-level
boundaries without treating physical lines as records. JsonStream
validates the entire raw span before the caller can consume it.
The [Go oracle](../../tests/library/oracle/json_decoder.go) compares
`json.Decoder.Decode` into `json.RawMessage`, each value's original
bytes and `InputOffset`. It exercises adjacent roots, exponent signs,
leading zeros, quotes and escapes, duplicate keys, pretty-printed
containers, trailing whitespace, a malformed middle record, 10,000
versus 10,001 levels, every prefix of a nested UTF-8 value and 64
generated streams. Each short sequence also checks every two-chunk
split against the whole window. These include cuts inside a multibyte
character, string escape and number. For each accepted value the exact
raw length must fit and a one-byte shortage must fail.

Unlike Go RawMessage, the Wavelet reader rejects invalid UTF-8 and
unpaired UTF-16 surrogate escapes. The oracle marks these dedicated
negative cases explicitly. Error text and failure positions inside a
bad value are outside the comparison. InputOffset stays at the previous
successful end. A zero byte budget permits whitespace and EOF alone.

Set `WVL_LIBRARY_JSON_LARGE=1` for a [256 KiB stack check](../../tests/library/encoding/json_decoder/limits.mjs)
at the one MiB ceiling. It verifies the following adjacent value,
invalid positions and an oversized number.

```sh
WVL_LIBRARY_GROUP=service WVL_LIBRARY_TARGETS=js WVL_LIBRARY_JSON_LARGE=1 \
  bash tests/library/check.sh /absolute/path/to/wvl
```

### Reading adjacent JSON from grants

[GrantJson](../encoding.md#iterate-values-from-a-json-reader) supplies
successive chunks to JsonDecoder and keeps the unread suffix for the
next call. A [Wavelet program](../../tests/library/encoding/json_decoder/read.rs.wvl)
takes a Reader and Writer. It sends one compact line per valid value,
with a 4,096-byte value limit, a 16,384-byte input limit and a
64-record limit. It reports the delivered count, last accepted
InputOffset and issue. A bad record ends delivery without retracting
earlier records. Both handles close explicitly.

The [Go test](../../tests/library/encoding/json_decoder/check.go)
takes 23 ordinary and 23 typed problem responses from the local
HTTP routes. It indents each response and removes the separators
between alternating roots. Decoding and compacting must reproduce
each original response byte for byte, including escaped text. The
service gate sends both verified sets of replies to its existing
[structured log check](../../tests/library/log/grant/check.sh).
Other cases cover empty input, adjacent numbers, strings split within
UTF-8, a malformed middle record, truncated UTF-8, unpaired surrogate
escapes, and the exact and over-limit cases for all three budgets.
The 21 inputs each run with 1-, 7- and 4,096-byte transfers. The
63 runs are additional to the in-memory comparison totals.

The gate checks all output bytes, counts, offsets, errors and handle
closure. A mutation that drops unread bytes must fail on the first
set of HTTP replies. Four programs with a closed or revoked Reader
or Writer must fail compilation without producing a runnable file.
Run independently to build the same local routes and exercise both
reply formats.

```sh
bash tests/library/encoding/json_decoder/check.sh /absolute/path/to/wvl
```

### JSON Lines on granted streams

[JsonLines](../encoding.md#read-json-lines-on-granted-streams) combines
GrantLines with JsonFormat. Use the cursor when an application needs to
process one record at a time. `copyLines` transfers complete compact
records to a Writer, ending each with LF. It checks record count and
output bytes before writing a row. On invalid input, previously written
records remain in the destination. Use [JsonDecoder](#iterating-json-values)
for adjacent or multi-line values within one byte window.

The [granted program](../../tests/library/encoding/json_lines/read.rs.wvl)
processes up to 1,024 records, with a 4,096-byte line limit and a 65,536
byte output limit. The [Go comparison](../../tests/library/encoding/json_lines/check.go)
runs 21 inputs with transfer limits of 1, 7 and 4,096 bytes. It compares
the full accepted prefix, record count, logical offsets, diagnostics
and grant cleanup. For one-byte transfers it checks the exact number
of reads and writes. One input consists of all 648 records emitted by
the [TextListCase oracle](../../tests/library/oracle/list_case.go).
These 63 grant runs are separate from the table totals.

The [gate](../../tests/library/encoding/json_lines/check.sh) requires
four stale Reader or Writer programs to fail before producing a file.
It also denies a missing input grant and preserves an existing output.
Run these checks independently with the same local Go and Node tools.

```sh
bash tests/library/encoding/json_lines/check.sh /absolute/path/to/wvl
```

### Copying a prefix

`GrantCopy.copyN(destination, source, count)` takes a granted Writer,
a granted Reader and a byte count from 0 through 32 MiB. Include
`CopyPlan` and `GrantCopy` on JS and declare `needs { Streams }`.
Check `Transfer_written` and `Transfer_error`. A zero-byte request
performs no transfer. Exact completion leaves the next byte unread.
Early EOF returns `EOF` and leaves the prefix already written. The caller
owns and closes both streams. The host still enforces each stream's
remaining byte budget. Host I/O errors stop execution.

The pure plan requests at most 32 KiB and credits the bytes actually
written. The [oracle](../../tests/library/oracle/copy.go) compares Go's
generic copy loop with the plan, including short and invalid writes.
The [file test](../../tests/library/io/copy/check.go) runs actual grants
with transfer limits of 1, 7 and 65,536 bytes. Its 33 runs count separately
from the table totals. The optional map test uses this same program to
create a file ending inside a real geometry record.

### Independent file windows

Use `GrantFile.readAt(directory, relativePath, offset, count)` on JS
with `needs { Files, Streams, State }`. The result is a `ReadBlock.Block`.
A partial window returns all available bytes with `EOF`, including an
empty result beyond the end. A zero-byte request with a valid offset
succeeds after checking access. A negative offset reports
`negative offset`. A negative count violates the contract.

The count must fit 1 MiB and the end offset must fit 32 MiB. A request
outside those budgets returns `read exceeds grant window` before
opening the file. Each valid request uses `open_source` and closes the
private reader, including on short reads. Other cursors keep their
positions. The existing [directory grant checks](../resources.md#programs-and-grants)
cover the path and the device and inode captured during enumeration.
The contents can still change in place, including between requests.

The host only offers forward reads. The adapter discards the prefix
in chunks of at most 64 KiB. It retains the requested payload and
uses O(offset + count) transfer work. For repeated access to many
records use a retained section if the source fits the memory budget.
The [file comparison](../../tests/library/io/windows/check.go)
checks output from the [Wavelet program](../../tests/library/io/windows.rs.wvl)
against Go on 27 files with different lengths and transfer limits.
A 64 MiB sparse fixture reads four bytes ending at the 32 MiB limit
in 513 transfers. The test also rejects a path outside the grant and
the compiler rejects a revoked directory. These file tests run separately
from the in-memory comparison totals.

### Reading a section

Start with `SectionReader.section(v)` for an existing ByteView or
`fromBytes(bytes, start, length)` for a window within Bytes. The whole
section must fit the backing bytes. Operations return a new cursor.
`seek(cursor, delta, origin)` uses 0 for the section start, 1 for the
current position and 2 for the section end. Positions beyond the end
are allowed. An unknown origin, negative result or signed overflow
sets `issue` and preserves the previous position.

Use `readNext(cursor, count)` for sequential reads and
`readAt(cursor, offset, count)` to leave the position unchanged.
`part(result)` exposes a window over the original source. Use
`data(result)` to extract its bytes. At or past the end, even a
zero-length request reports EOF. A short indexed read reports EOF
alongside the bytes. A short sequential read succeeds and a following
read then sees EOF. A new operation replaces the previous status.

The [map test](../../tests/library/encoding/shape_index.rs.wvl) walks
a .shx index sequentially, seeking past its header. It reads each .shp
record by offset and checks the length, number and byte coverage. See
the [Natural Earth check](../encoding.md#inspect-the-layer) to exercise
127 records. All seeking here is in memory. A Reader grant remains
forward-only.

### Exact and bounded input

Use `GrantRead.readFull(reader, size)` to request exactly `size` bytes.
For a variable amount, `readAtLeast(reader, capacity, need)` stops
after the first transfer reaching the minimum. It can consume more
than the minimum, up to the capacity. The return type is
`ReadBlock.Block`. Check `Block_error` and read the bytes in `Block_data`.

| Condition | Error | Data |
| --- | --- | --- |
| Enough bytes | Empty string | Received prefix |
| Zero requested | Empty string | Empty, no read |
| Minimum exceeds capacity | short buffer | Empty, no read |
| EOF before the first byte | EOF | Empty |
| EOF below the minimum | unexpected EOF | Received prefix |
| Whole document exceeds limit | input too long | Empty |

The first two operations cap the destination size at 1,048,576 bytes.
For a complete document use `readBounded(reader, limit)` with a limit
between 0 and 1,048,575. It may consume one extra byte to distinguish
a complete document from a truncated prefix. The source is a synchronous
[granted JS reader](../resources.md#programs-and-grants). The caller
owns its lifetime and needs `Streams` and `State`. Runtime permission or
stream failures still stop execution. The in-memory `minimum`, `exact`
and `bounded` forms take Bytes as the first argument.

The [transfer probe](../../tests/library/io/blocks.rs.wvl) compares
a sequence of seven reads on a single cursor against Go. Twelve
inputs with transfers limited to 1, 4 or 4,096 bytes give 36 runs
outside the table totals. The [Go test](../../tests/library/io/granted.go)
checks returned data, error strings, subsequent bytes, read calls and
closure of both grants. The ledger caps its reference table at 65,536
bytes and the Natural Earth probe caps its input ZIP at 100,000 bytes.

### Buffered line input

`Bufio.scanLines(bytes, eof)` and `scanBytes` return a `Split`.
A positive `Split_advance` means a token is ready. A zero value means
more input is needed or the stream is exhausted at EOF. The byte
splitter consumes one octet, including invalid UTF-8. Go's
[SplitFunc contract](https://github.com/golang/go/blob/go1.26.5/src/bufio/scan.go#L43-L67)
excludes empty non-final input. Wavelet returns zero in that case.
The line splitter drops the newline and one immediately preceding CR.
It also drops one trailing CR on the final unterminated record.

Use [GrantLines](../../stdlib/io/lines.rs.wvl) in a JS grants program
with `needs { Streams, State }`. Call `lines(reader, limit)` to read the
first token. While `hasLine(l)` is true, read `token(l)` and replace
the cursor with `nextLine(reader, l)`. `inputOffset(l)` counts bytes
through the line ending, excluding any prefetched bytes. At the end
check `issue(l)` and close the reader, including after a length error.
Use the same reader throughout. The cursor contains buffered data,
so interleaving independent reads or replaying an old cursor can skip
or duplicate data. The API does not implement seeking or cancellation.

The limit ranges from 1 through 1,048,576 bytes. It includes the LF or
the space needed to probe for EOF. A 65,536-byte limit accepts 65,535
bytes plus LF or EOF. A full buffer without LF reports `line too long`.
Each transfer requests at most 4,096 bytes. The scanner examines each
new chunk once and uses logarithmic stack depth for repeated short reads.

The [stream comparison](../../tests/library/io/granted.go) runs the
[Wavelet grants program](../../tests/library/io/granted.rs.wvl) on nine
inputs with transfers limited to 1, 7 or 4,096 bytes. It compares raw
tokens, lengths, offsets and failure status with Go Scanner, and checks
for two explicitly closed streams and zero active grants. The runner also
rejects scanning after close or revocation at compile time. These 27 file
runs are separate from the split-function counts below.

### XGo line iteration

The [GoGen receiver table](https://github.com/goplus/gogen/blob/v1.26.7/builtin.go#L847-L861)
maps `os.File.XGo_Enum` to `EnumLines`. The [XGo registry](https://github.com/goplus/xgo/blob/80e3d6a1446e7d7715b4aa66e08684463747df8b/cl/builtin.go#L65-L82)
selects [qiniu/x Lines and BLines](https://github.com/qiniu/x/blob/v1.19.3/osx/osx.go#L47-L118).
Both use a scanner with a default 65,536-byte limit.

In a Wavelet grants program, use `GrantLines.eachBytes(r, w, visit)`
for arbitrary byte lines or `eachText(r, w, visit)` for UTF-8 input.
The visitor takes one token and returns `Emission(bytes, more)` with
the State effect. The traversal writes those bytes to `w`. It passes
neither grant to the callback. With `more = false` the returned cursor
still points to that record. This avoids asking for a later record
that may itself exceed the limit. Use `forEach(r, w, limit, visit)` for
a custom size limit and a visitor receiving the full Line cursor.
See the [file program](../../tests/library/io/granted.rs.wvl) for all
three forms. The caller closes both grants.

A Go string can contain malformed UTF-8. Wavelet rejects malformed
input before the Text callback, closes both grants automatically and
emits no bytes for the bad line. The byte callback preserves that input.
For an oversized line, the upstream iterator panics. Wavelet reports
`line too long` on the returned cursor. The [optional XGo oracle](../../tests/library/xgo/lines/check.go)
maps only that specific panic for comparison. The default suite uses
Go Scanner in the same 30 file cases. Neither test requires downloading
a dependency during the run.

To prepare the optional source before running offline, save this
digest-checked file locally.

```sh
mkdir -p .artifacts
curl -fsSL https://raw.githubusercontent.com/qiniu/x/v1.19.3/osx/osx.go -o .artifacts/osx.go
WVL_LIBRARY_XGO_LINES="$PWD/.artifacts/osx.go" bash tests/library/check.sh /absolute/path/to/wvl
```

### Byte window search

[ByteView](../encoding.md#search-a-byte-window) compares arbitrary
binary data as unsigned octets. The first differing octet determines the
order. If one view prefixes another, the shorter one sorts first. Equality
uses the bytes in the windows. It does not compare backing storage or
start offsets. Empty needles match at both boundaries. Overlapping
matches are included. All searches use balanced recursion. Byte searches
are linear and subsequence searches can take the product of the two
window lengths on repetitive data.

The [Go byte checks](../../tests/library/oracle/bytes.go) position
nonzero sentinels outside views and exercise malformed UTF-8, repeated
needles, high octets, invalid windows and integer values outside the
octet range. The separate source check scans for LF at each logical line
start in [FlatRun](../../compiler/driver/flat.rs.wvl). Its count varies
by source revision and is excluded from the table. The compiler keeps
its existing scanner. The [USTAR reader](../../stdlib/encoding/tar.rs.wvl)
uses equality for the magic and version and indexByte for fixed-length
names. The [gzip reader](../../stdlib/encoding/archive.rs.wvl) uses
indexByte to find the bounded name and comment terminators.

### Byte order

Use `ByteView` to read 16, 32 or 64 bits at any byte offset within
a window. The `be` suffix selects big-endian order and `le` selects
little-endian. With bytes `80 01`, `u16be` reads 32769, `i16be` reads
−32767 and `u16le` reads 384. Check `Word_error` before using `Word_value`.
For `u64be` and `u64le`, check `Wide_error` and use `Wide_low` and
`Wide_high`. The Go comparison includes both orders at unaligned offsets.
Go panics on a short read. A failed Wavelet read returns an error and
zeroes all numeric fields, even when the backing buffer contains bytes
beyond the requested window.

On JS use `BinaryFixed.pack(x, width, little)` to write one word or
`appendWord(out, x, width, little)` to extend a Buffer. Both require State.
Width is 2, 4 or 8 bytes. As with an explicit Go conversion to uint16,
uint32 or uint64, only the low bits remain. False selects big endian.
For example, `pack(-2, 2, false)` yields the bytes `ff fe`. The pure
`wireByte` operation exposes each octet without building a buffer.
`append` preserves a Bytes prefix and `put(dst, pos, x, width, little)`
returns a copy of dst with just that window updated. Both copy the full
input. Check `canPut(dst, pos, width)` first for untrusted offsets.
A failed precondition aborts before any bytes are written.

The [offline Go check](../../tests/library/oracle/fixed.go) compares
359 words, including both signed endpoints, against both Go byte orders.
It checks every octet, the assembled word, an append after a binary prefix,
and updates at varying positions in a 13-byte destination. The test
runner also rejects a short write, width 3, position −1 and the largest
signed position, and checks that the original byte string survives.
Run `WVL_LIBRARY_TARGETS=js bash tests/library/check.sh /absolute/path/to/wvl`.

The [ESRI geometry reader](../../stdlib/encoding/shapefile.rs.wvl)
uses `u32be` for the file code, file size, record numbers and content
lengths. Shape types and coordinates are little-endian. The
[optional Natural Earth check](../encoding.md#inspect-the-layer)
runs the two orders together on a pinned source archive.

### HTTP route dispatch

Include `HttpRoutes` alongside [LocalRoute](#local-route-resolution)
and its imports. Build a table by applying `register` to `empty()`.
The final argument identifies the application handler. The table
selects a handler by name and provides decoded parameters.

```text
let books = register(empty(), "GET", "/read/{book}", "book");
let table = register(books, "GET", "/read/today", "current");
let result = dispatch(table, "GET", "/read/A%3FB%23C");
pathValue(result, "book")
```

The result is `A?B#C`. For `/read/today` the literal wins in either
registration order. A blank method matches all supported verbs. GET
also accepts HEAD. A narrower rule wins only if every request it accepts
also matches the broader rule. Overlap without a strict subset, including
duplicate patterns, invalidates registration. Check `issue(table)`.
A failed registration leaves no working subset and dispatch returns 500.

Use `Match_status` to distinguish success (200), rejected input (400),
missing route (404) and unsupported method for a known route (405).
On success use `Match_id` and `pathValue`. On 405 use `Match_allow`
for the sorted, deduplicated methods. The
[query service](../../tests/library/net/query_host.rs.wvl) reads
`HttpHost.rawPath()` before decoding. It uses `replyAllow` and
`replyStatus` on the updated [Node host](../node.md).

The profile supports at most 128 registrations. Each pattern permits
32 path segments and 1,024 scalar positions. Capture names are distinct
ASCII identifiers up to 64 characters. Use `/{$}` for the root and
`/books/{$}` for an exact trailing slash. A single named wildcard
captures a nonempty segment. Methods start with an uppercase ASCII
letter and allow further uppercase letters, digits and hyphens up to
32 characters. The entire table's method list must fit 512 bytes.
Hosts, CONNECT, subtree and remainder wildcards, automatic redirects
and request body handling are outside this profile. Dispatch expects
the original escaped pathname only. It rejects unclean paths and
encoded separators under the local route rules.

The [Go comparison](../../tests/library/oracle/routes.go) uses ServeMux
with modern routing enabled. It exercises 1,296 ordered pairs at
registration and records matched handlers, parameters, statuses and
Allow values from actual requests. The
[live mode](#url-query-values) adds 14 raw loopback HTTP checks,
including the exact bytes after HEAD headers, 405 Allow and a subsequent
successful response with no stale header.

### Nullable SQL scans

Include [SqlScan](../../stdlib/database/scan.rs.wvl) with Strconv.
The [Node host](../node.md#scoped-sql-results) returns empty text for
a NULL cell, an empty string or a missing position. A single host value
cannot distinguish them. Select each stable SQL value followed by its
`IS NULL` result. Keep the SQL fixed and bind user parameters separately.

```sql
SELECT name, name IS NULL, flag, flag IS NULL FROM demo.items
WHERE id = ?1
```

For this projection use `scan(StringColumn(), name, marker)` and
`scan(BoolColumn(), flag, flagMarker)` on the two pairs. Marker text
`"1"` with an empty value yields `Missing()`. Marker `"0"` denotes
a present value, including an empty string. A missing marker, any
other spelling or a nonempty value paired with `"1"` gives
`ScanError()`. Check `isValid` first. `isNull` is true only for
`Missing()`. Typed values are `StringCell`, `IntegerCell` and
`FlagCell`. Integer scans use signed base ten with 64-bit limits.
Boolean scans accept the same spellings as Go ParseBool.
Present fields may occupy at most 65,536 UTF-8 bytes.

The [oracle](../../tests/library/oracle/scan.go) uses Go's nullable
scanners on nil and string inputs. It covers signed limits, empty
and malformed values, hidden NULs, Unicode and noncanonical flags.
Marker checks and the size bound are Wavelet-specific. This projection
cannot recover omitted SQL values, infer a schema, detect every reordered
pair or restore a database value's original storage type.

### Bounded SQLite pages

[SqlPage](../../stdlib/database/page.rs.wvl) maps a borrowed
`SqlRows.RowView` to a bounded JSON result using the
[nullable pair contract](#nullable-sql-scans).
Call `project(rows, columns, mode, maxBytes)` inside
[SqlRows.withRows](../node.md#scoped-sql-results).
Use fixed SQL and construct the ordered column list to match it.
For example, the query above with `LIMIT 17` can be read as follows.

```text
let name = Column("name", StringColumn());
let flag = Column("flag", BoolColumn());
let cs = Columns_push(Columns_push(Columns_empty(), name), flag);
let result = project(rows, cs, AllRows(16), 4096);
```

`FirstRow()` returns one JSON object, ignoring subsequent rows like
[Go QueryRow](https://github.com/golang/go/blob/go1.26.5/src/database/sql/sql.go#L1834-L1857).
`UniqueRow()` also rejects a second row. Both return `NoRows()` if
the query is empty. `AllRows(n)` requires 0 through 256 as a limit
and returns a JSON array, including `[]` for zero rows. A row beyond the
limit fails the whole page. Use SQL `ORDER BY` and `LIMIT` as well,
allowing one extra row when checking cardinality. These bounds limit
output after the host has materialized the result. They do not bound
SQLite execution time or memory during the query.

Check `Result_outcome` before reading `Result_count` and `Result_body`.
Only `Ready()` carries data. `NoRows()`, `TooManyRows()`,
`InvalidProjection()`, `InvalidValue()` and `OutputLimit()` each clear
the count and body. The schema requires 1 through 32 distinct nonempty
keys of at most 128 UTF-8 bytes. A missing marker on any visited row
fails that projection. Extra trailing SQL columns are ignored. An empty
result cannot establish the actual SQL projection. Output budgets may
range from 0 to 1,048,576 UTF-8 bytes, including brackets and commas.

The [catalog service](../../examples/service/catalog.rs.wvl)
uses fixed SQL with a bound group identifier and a four-row page.
It sends [HTTP problem replies](#http-problem-replies) for missing rows,
excess results, invalid fields and an unavailable database. It commits
the response only after `withRows` releases its result. The
[Go check](../../tests/library/database/pages/check.go) compares sixteen
service responses to Go nullable scans and marshaled JSON. Both signed
64-bit limits retain their decimal spelling on the wire. Consumers
that use binary64 for JSON numbers may lose integer precision.

The [lifecycle check](../../tests/library/database/pages/pressure.rs.wvl)
runs 320 queries and an exact 256-row page in a single request, including
zero rows, early return, malformed marker pairs, repeated column names
and one-byte-short output. Removing the release from a test copy of
SqlRows makes the same request fail. The default gate uses local Node 26
SQLite, Go and the one-shot host. To compare statuses on real loopback
requests, run the same test with the HTTP option.

```sh
WVL_LIBRARY_HTTP=1 bash tests/library/database/pages/check.sh /absolute/path/to/wvl
```

### MIME media types

Include [MediaType](../../stdlib/net/media.rs.wvl) with TextSearch on JS.
`parse` accepts one type/subtype with at most 16 parameter occurrences
in 1,024 UTF-8 bytes. Names fold ASCII case. `has` distinguishes an empty
quoted string from a missing key. Parameter values keep case, embedded
separators, UTF-8 and ordinary filename backslashes. Identical duplicates
coalesce, conflicting duplicates fail. A final semicolon is accepted.
Whitespace outside quoted values is limited to space and tab. Unsupported
forms include disposition-only tokens, extended parameters and continuations,
and control characters other than tab. Any failure leaves a nonempty
`issue`, empty `name` and zero fields, including Go parameter errors where
Go may retain the type.

`jsonQuality` uses an independent, bounded
[Accept policy](https://www.rfc-editor.org/rfc/rfc9110.html#section-12.5.1)
for the Node host's one representation, `application/json; charset=utf-8`.
It returns thousandths from 0 through 1000 or −1 for rejected syntax.
Use `*/*` for an absent header. A present empty value accepts nothing.
A type/subtype match wins over a subtype wildcard, which wins over
`*/*`. An explicit matching charset wins within that specificity.
The highest weight breaks ties, and a specific zero can exclude a
wildcard. Unmatched constraints never satisfy a range. Limit each list
to 32 nonempty ranges and 1,024 bytes total. Use unquoted qvalues with
at most three decimals. Empty members, repeated parameters and trailing
semicolons fail this stricter list policy.

The [oracle](../../tests/library/oracle/media.go) compares ordinary media
parameters against Go, enumerates ASCII punctuation and tests formatted
thousandths. The size boundaries and Accept policy are Wavelet checks.
The eight [laws](../../tests/library/net/media.lawspec) include a
specific JSON exclusion and quoted separators across ranges.

[NegotiatedCatalog](../../examples/service/negotiated.rs.wvl) uses
[HttpHost.acceptHeader](../node.md#offer-json-on-request) before running
a query. Run the HTTP option above to include the
[Go client](../../tests/library/database/pages/accept/check.go).
It sends 32 requests using the original endpoint, the opt-in catalog
and a [host lifetime probe](../../tests/library/database/pages/accept/late.mjs).
The client checks JSON media parameters with Go, status and body,
combined, absent and empty Accept, Vary on errors and HEAD, and isolation
between requests. Two host mutations remove Vary and retain access
past synchronous dispatch. Both must fail the loopback checks.

### HTTP problem replies

Include [HttpProblem](../../stdlib/net/problem.rs.wvl) and the
[JSON reply modules](../encoding.md#build-a-typed-json-reply).
`statusText(code)` returns Go's standard phrase for a known status
and empty text otherwise. `prepare` accepts recognized 4xx or 5xx
errors with up to 4,096 UTF-8 bytes of public detail. The maximum
output budget must be between 0 and 32,768 bytes. An empty detail is
omitted. Keep private request values, paths and diagnostics out of
the detail. The service example uses a fixed message for each public
error condition.

```text
let reply = prepare(Problem(404, "Choose a listed resource."), 256);
Reply_body(reply)
```

```json
{"detail":"Choose a listed resource.","status":404,"title":"Not Found","type":"about:blank"}
```

Check `Reply_error(reply)` before setting the HTTP status from
`Reply_status(reply)`. Failed preparation returns a nonempty error,
status zero and no body. Successful output uses a restricted RFC 9457
shape. The current transport serves `application/json`. Content
negotiation, `application/problem+json`, localized titles, custom
problem types, instances and extensions remain open. Errors issued
by the host before application dispatch retain the host's format.

The [query service](../../tests/library/net/query_host.rs.wvl)
keeps its original `serve` entry and `{"error":true}` replies.
Use [ProblemHost](../../tests/library/net/problem_host.rs.wvl) as
the service entry at build time to select `serveProblems` instead.
The [runner](../../tests/library/net/routes/check.sh) checks both
entries against the same successful responses. The
[Go comparison](../../tests/library/oracle/problem.go) covers codes
−1 through 700, exact byte limits, embedded JSON punctuation, HTML
escaping, Unicode and control bytes. To exercise the actual loopback
transport, use Node 26 and the local Go compiler.

```sh
out=$(mktemp -d)
WVL_LIBRARY_HTTP=1 bash tests/library/net/routes/check.sh /absolute/path/to/wvl "$out"
```

### Read HTTP problems

Use [ProblemRead](../../stdlib/net/problem_read.rs.wvl) on JS alongside
HttpProblem and [JsonObject](../encoding.md#index-a-json-object).
`receive(v, status)` requires the HTTP status to agree with the
embedded number. For a previously captured body with no transport
metadata, `decode(v)` checks only the body. Both require a complete
object in at most 32,768 bytes. `fromIndex(o)` accepts a previously
validated JsonObject index under the caller's byte limit and rejects
any repeated names. The [audit](../../tests/library/log/grant/audit.rs.wvl)
uses this form with a 4,096-byte line limit. It records a rejected
event and its index, without copying any detail, path or query string.

Require `Received_error(r) == ""` before using `Received_problem(r)`.
On error the problem has status zero and empty detail. Required names
are `type` with the exact string `about:blank`, a recognized integer
`status` in 400–599, and the corresponding exact Go status phrase in
`title`. The optional `detail` must be a nonempty string up to 4,096
UTF-8 bytes. Empty detail is omitted by the paired writer.
Additional names and localized titles are outside this profile.
No media type or response header is inferred from captured bytes.

The [Go oracle](../../tests/library/oracle/problem_read.go) uses
`json.RawMessage`, token counts and `http.StatusText`. It checks codes
399 through 600, mismatched transport status, duplicate and escaped
names, mistyped fields, extra keys, invalid bodies, exact and over-limit
sizes and writer round trips. The strict member set is a local
restriction on the format produced by this service. The Go standard
library supplies the JSON operations and status strings. Run
`WVL_LIBRARY_GROUP=service bash tests/library/check.sh /absolute/path/to/wvl`
for both reader and writer, the actual service and the audit. Mutations
that accept a conflicting status or ignore the title must fail.

### Local route resolution

Include `SlashPath` and `LocalRoute` alongside the [query modules](#url-query-values).
Pass a normalized root-relative base and a local reference to `resolve`.
Use `Link_error(result)` for diagnostics. Failed results have empty
components and an empty `href`. `Link_path` keeps the escaped path,
`Link_query` includes a leading question mark if present, and
`Link_fragment` includes the hash. `part(link, i)` decodes one
zero-based segment without treating plus as space.

```text
let next = resolve("/read/ISA/1?pane=reader", "../A%3FB%23C?q=A%2FB#verse");
href(next)
```

The result is `/read/A%3FB%23C?q=A%2FB#verse`. The second path part
is `A?B#C`. Use `segment` to escape one application key, checking for
an empty result before joining it to a path. The Node host decodes
the full path, while DOMPage decodes individual segments. To keep the
same boundaries in both, encoded slashes and backslashes are refused
inside the path. Query and fragment data may contain these escapes.

The profile accepts up to 8,192 ASCII characters in each input and
the output, with fewer than 256 literal slashes in a path. Encode
non-ASCII data as UTF-8 percent escapes. Scheme and authority references,
repeated path separators, malformed escapes, encoded dot segments and
empty fragment markers are outside the profile. The query must pass
`UrlQuery` checks. For an empty reference with an existing fragment,
Go retains the fragment while the browser discards it. A fragment
reference can also lose an inherited empty query marker in Go. Both
cases return errors.

For browser updates include `RouteHistory`. Its `current()` reads
the local portion of the browser's HTTP or HTTPS address. `pushRoute`
and `replaceRoute` resolve against it before touching history. The
[Chrome page](../../tests/library/net/local_page.rs.wvl) checks address
changes, rejected updates and restoration. The
[Go corpus](../../tests/library/oracle/local_route.go) compares 448
accepted references with [WHATWG URL](../../tests/library/net/whatwg.mjs).
There are 49 additional route refusals and 18 segment cases.
The Node test also follows the emitted sibling link to `A?B#C`.
Use the [live test command](#url-query-values) below.

### URL query values

Include `TextSearch`, `TextReplace`, `TextParts`, `TextList`, `TextOrder`,
`EscapedText` and `UrlQuery`. Pass the contents after the first question
mark to `parseQuery`, or use `fromSearch` to strip one optional leading
question mark from a DOM or HTTP search string. Pass only the query.
The parser does not split a full address or remove a fragment.

```text
let initial = fromSearch("?layer=Relief&pane=map&layer=Roads");
let changed = add(set(initial, "pane", "reader"), "q", "A+B 文");
search(changed)
```

This returns `?layer=Relief&layer=Roads&pane=reader&q=A%2BB+%E6%96%87`.
`encode` omits the question mark. Both functions return empty text for
an empty query. `keys` returns distinct decoded keys in Go order.
`all` preserves arrival order for each key. Use `has` to distinguish
an empty first value from an absent key when calling `get`. Start a
new query with `empty()`. `set` replaces all values for a key and
`del` removes the key. Updates leave the original unchanged.

Check `issue(q) == ""` before using a link. A malformed escape,
non-scalar UTF-8, unescaped semicolon or exceeded budget discards all
settings. Further updates preserve the error. Go returns its other good
settings alongside a parse error and can represent invalid UTF-8.
The Wavelet profile allows up to 256 settings, including empty ones
between separators, 16,384 input scalars and 16,384 encoded ASCII bytes.
The optional leading question mark is outside these limits.

The [shared link builder](../../tests/library/net/links.rs.wvl) takes
the current query, resets pagination, switches panes and adds a layer.
The [Node handler](../../tests/library/net/query_host.rs.wvl) follows
the routes used by [NodeChecks](../../tests/node/service.rs.wvl).
It rejects both a bad query and a valid input that would exceed the
budget when updated. The [Go probe](../../tests/library/net/routes/check.go)
compares 23 one-shot responses byte for byte with Go Marshal,
including following returned links and escaping HTML in the query.
The host adds one newline in one-shot mode.
`WVL_LIBRARY_HTTP=1` runs the same requests against an ephemeral
loopback listener and checks the HTTP status codes.
The [history test](../../tests/library/net/query_page.rs.wvl) uses
`DOMPage.pushAddress`, `replaceAddress`, `searchString` and `query`
with the same link builder. The gate always builds the page. Run both
live checks with Node 26 and Chrome installed.

```sh
WVL_LIBRARY_HTTP=1 WVL_LIBRARY_BROWSER=1 bash tests/library/check.sh /absolute/path/to/wvl
```

### Content type detection

The [detector](../encoding.md#inspect-a-content-type) examines a valid
byte window, clipping input at 512 bytes. It follows Go's signature
order for documents, byte order marks, images, audio, video, fonts,
archives and Wasm. The fallback control-byte test can classify invalid
UTF-8 as text. It does not distinguish JSON or JavaScript from plain
text. The [oracle](../../tests/library/oracle/content_type.go) checks tag
termination, truncated and corrupted signatures, byte order marks,
MP4 box lengths and brands, each possible final byte inside and
outside the sample and shifted inputs.

The separate Reader helper applies an exact, case-sensitive expectation
to the result. It neither parses parameters nor infers any access
permission. Empty and unidentified binary data never match.
The [granted consumer](../../tests/library/net/header.rs.wvl) opens its
writer only for matching headers. The [Go check](../../tests/library/net/check.go)
compares returned bytes, next-byte offsets and transfer and close counts.
It tests a generated HTML page and the LawSpec manifest under incorrect
PNG labels. The Wasm target adds a mislabeled compiled program.
`WVL_LIBRARY_BROWSER=1` tests a real Chrome screenshot under a WebP label.
The optional map ZIP and LawSpec tarball exercise archive signatures.
The gate rejects closed and missing grants as well as invalid views.
See [test commands](#tests).

### Binary Base64

The [JS byte codec](../encoding.md#base64-for-binary-payloads) accepts
ByteView inputs. It uses a single pass and a private buffer to decode.
A separate pure scan uses the same transitions to predict the exact
decoded size. The scope excludes streaming, custom alphabets and error
position equivalence. Decoding discards partial output on error.

The [Go oracle](../../tests/library/oracle/binary_base64.go) exercises
each possible byte in each slot, padding across line breaks and every
last symbol for two and three significant digits. The laws cover
alphabet isolation, padding, limits and length arithmetic. Go checks
the actual bytes separately.

The [page test](../../tests/library/encoding/binary_page.rs.wvl) uses
`wvl page --embed` to package the compiled BitChecks Wasm, or the
LawSpec package manifest when Wasm is disabled. The
[Go reader](../../tests/library/oracle/page64.go) extracts the module
data URL and its linked asset table. It verifies the original file
and checks eight additional calls against the Wavelet codec for the
script and asset. These depend on the existing compiler output format.
The browser loader itself remains unchanged.

To exercise the page with Chrome installed, run the following command
from the checkout. The page checks the linked cache, both alphabets,
short budgets and a malformed final group offline.

```sh
WVL_LIBRARY_BROWSER=1 bash tests/library/check.sh /absolute/path/to/wvl
```

### Binary hex

[BinaryHex](../encoding.md#encode-and-decode-hex-bytes) converts byte
windows directly. `encodedLen` rejects negative lengths and signed
overflow with −1. `decodedLen` rejects negative lengths and rounds down
for an incomplete pair. The pure scan returns the count of complete
pairs, error category and the offending byte and offset when present.
A missing byte or offset uses −1. The byte budget covers output only.
The API does not stream, append to a caller buffer or produce a hex dump.

The [oracle](../../tests/library/oracle/binary_hex.go) uses Go AppendEncode
and AppendDecode. It places each possible octet in both digit positions
and at the end of an odd input. Every payload has sentinels outside the
visible window. The diagnostic prefix agrees with Go on syntax errors.
The strict decoder separately checks that no bytes escape on an error.
The six laws cover the pure plan, digits and sizes. The oracle, JS
smoke test and malformed transport rejection exercise buffer writes.

[Varint comparisons](../../tests/library/compare.mjs) pass Go's hex
inputs through this Wavelet decoder. Node checks the bytes independently
and decodes the expected answers. When Wasm runs, the section inspector
checks both compiler artifacts in both letter cases and rejects malformed
tails after otherwise complete modules. See [test commands](#tests).

### Variable-length integers

`VarintWord` exposes the encoded width and individual octets on all
nine scalar targets. A signed Int carries the full 64-bit pattern for
unsigned inputs. `unsignedWidth(-1)` returns 10. `unsignedByte(-1, 9)`
returns 1. Signed values use Go's ZigZag convention, so `signedByte(-1, 0)`
returns 1. WebAssembly's signed LEB128 uses another representation.

For input, `addGroup(prior, i, payload)` adds seven payload bits at
group index `i`. The prior low groups must fit in 7 × i bits. A tenth
group can carry only 0 or 1. Invalid payloads, indices and overlapping
prior values fail contracts. The Go oracle checks each step by terminating
successive prefixes and decoding each with binary.Uvarint.

On JS include `ByteView` and `VarintWord` with `BinaryVarint`.
`putUvarint(word)` and `putVarint(value)` allocate byte strings.
`appendUvarint` and `appendVarint` extend the supplied Buffer. These
writers need State. The pure readers `uvarint(bytes)` and `varint(bytes)`
return a decoded result. Use `readUnsigned(view, offset)` or
`readSigned(view, offset)` to stay within an existing byte window.

For a positive `consumed(result)`, `value(result)` holds the decoded
word. Overlong but valid encodings are accepted. Zero consumed indicates
insufficient bytes. A terminating tenth payload greater than one gives
−10. A tenth continuation without another byte still gives zero.
Any following byte gives −11. Both overflow cases return value zero.
The Go oracle checks every prefix of encoded boundary and sampled words,
plus malformed inputs, without converting 64-bit values to JS numbers.

When Wasm is enabled the [section inspector](../../tests/library/encoding/wasm.rs.wvl)
uses `readUnsigned` to check actual [Wavelet compiler](../../compiler/wasm/module.rs.wvl)
output. It checks the header, section boundaries, function and body counts,
bounded code-body lengths, terminal opcode and exact end of the file for
the pure BitChecks and GroupChecks fixtures. The inspector expects the
specific type, function, export and code section sequence of those fixtures.
It cannot validate arbitrary modules or instructions. The [host test](../../tests/library/wasm.mjs)
uses the native Wasm engine to validate and execute both programs. It
checks all incomplete prefixes, accepts a five-octet padded u32 and
rejects six-octet and overflowing lengths in accordance with the
[WebAssembly integer encoding](https://www.w3.org/TR/wasm-core/#binary-int).

### Fixed-width words

Import PortableBits with the same 27 names and signatures as
[GoBits](../go.md). Include stdlib/math/bits.rs.wvl in the build.
Narrow operations keep only the low bits and produce nonnegative values.
The 64-bit forms use the signed Int carrying the same pattern.
A logical right shift restores the sign bit at the next lower position.
Reversal rebases the final append before a multiplication can overflow.
Rotation takes the remainder before any negation, including for the
smallest signed distance. The implementation makes no timing guarantees.

The [smoke program](../../tests/library/math/bits.rs.wvl) imports all
27 operations. The runner compiles it a second time with the Go foreign
module and compares both runs to the expected result. It also checks the
portable web artifact against individual Go calls on every byte, signed
limits, powers of two, large distances and seeded 64-bit samples.

WordArithmetic exposes the two values returned by Go Add, Sub, Mul and
Div as separate functions to fit the scalar profile. For example,
`MulHigh64(-1, -1)` is −2 and `MulLow64(-1, -1)` is 1. Together these
are the full unsigned product of 2⁶⁴−1 with itself. The implementation
splits each input into 32-bit halves and then 16-bit factors. In long
division it preserves the high carry while doubling the partial remainder.
The runner checks failure on zero divisors, overflow, invalid carry and
invalid borrow. All 32-bit inputs except the carry or borrow truncate to
the low word before the operation and contract checks.

### Positions and splitting

Use `afterMatches(s, sep, k)` for the scalar position after k matches.
Zero matches end at zero. With an empty pattern the first match ends at
zero too. An empty separator in a split instead yields the individual
scalars. For example, `splitAt("🐢ab", "", 2, 1, "missing")` returns "ab".
`splitStart` uses the unbounded split. Absent positions return −1.
Repeated indexed access can rescan a prefix on each call.

For the JS vector profile, compile TextSearch, TextReplace, TextParts
and TextList together. For example,
`join(trimSpaceEach(split(" a , b ,", ",")), "|")` returns "a|b|".
TextList exposes no capacity because the Wavelet vector is immutable.
The JS run checks the original vector after a derived value is computed.

### Text pipeline

[TextReplace](../../stdlib/text/replace.rs.wvl) checks candidate starts
in expanding windows of the original text. A separator starting at the
last position in a window can finish outside it. A short field no longer
requires a search over a copy of every remaining suffix. Long repeated
patterns can still make matching expensive. [TextList](../../stdlib/text/list.rs.wvl)
joins balanced spans for splits and mapping. Its fields scanner carries a
pending token's start across branches. It classifies each input scalar
once using the same whitespace set as TextSearch. Vector concatenation
can still copy O(n log n) element references, and a split can revisit
prefixes while dividing a span.

The [Wavelet program](../../tests/library/text/pipeline/pipeline.rs.wvl)
uses a fixed
[Go generator](../../tests/library/text/pipeline/input.go).
For exactly `n` pieces starting at index zero, repeat and truncate
the following two cycles independently. Escapes use Go string notation.

```go
[]string{"12345678", "ἄ", "🐢", "a", "Z", "z", "a", "abc", "Æ",
    "a\u0301", "𝔄", "\x00", "甲", "", "", "x", ""}
[]string{"\t", "\r\n", "\u0085", "\u00a0", "\u1680", "\u2007",
    "\u2028", "\u2029", "\u202f", "\u205f", "\u3000", "  "}
```

The raw input joins the pieces with `:🐢`. The whitespace input instead
prefixes each piece with the corresponding gap from the second cycle.
The [comparison](../../tests/library/text/pipeline/check.mjs) requires
four results to agree byte for byte, each joined with `|` in the end.

- [Split](https://github.com/golang/go/blob/go1.26.5/src/strings/strings.go#L351-L361)
  preserves every piece, including adjacent and trailing empties.
- [SplitAfterN](https://github.com/golang/go/blob/go1.26.5/src/strings/strings.go#L335-L348)
  retains the separator on the left and uses the integer limit `n/2`.
- [Fields](https://github.com/golang/go/blob/go1.26.5/src/strings/strings.go#L375-L428)
  removes whitespace runs and returns only nonempty tokens.
- Split, then [uppercase each](https://github.com/golang/go/blob/go1.26.5/src/strings/strings.go#L684-L726)
  as for the XGo string slice operation. [Stable sort](https://github.com/golang/go/blob/go1.26.5/src/slices/sort.go#L33-L41)
  by scalar count. [Compact](https://github.com/golang/go/blob/go1.26.5/src/slices/slices.go#L358-L384)
  consecutive identical strings. Distinct equal-width strings retain their order.

A different byte count, different content, compilation failure, process
failure or stack overflow fails the gate. The comparison runs Node with
a 256 KiB stack and a 512 MiB old-space limit. The latter limits part of
the JS heap. Total process memory can exceed it. The routine gate uses 4,096 pieces.
The following also checks 131,072. The library suite includes the
TextReplace and TextList laws and rejects test copies that clip the
last candidate or forget a pending field across branches.

```sh
WVL_LIBRARY_PIPELINE_SIZE=131072 bash tests/library/text/pipeline/check.sh /absolute/path/to/wvl
WVL_LIBRARY_PROFILE_LAWS=1 bash tests/library/check.sh /absolute/path/to/wvl
```

### CSV and TSV

`Csv` reads and writes in-memory text on the JS vector profile.
Use `readAll(text, 44, 0)` for comma-separated records with a field count
inferred from the first nonblank record. Use `readAll(text, 9, 3)` for
three tab-separated fields. A negative count permits varying widths.
The separator is a Unicode scalar value. Zero, quote, CR, LF and U+FFFD
are invalid. A quoted field can include newlines, doubled quotes and the
separator. CRLF becomes LF even inside quotes. One trailing CR at the
end of the input is dropped. Blank lines are skipped. Spaces are data.

`problem(result)` returns the empty string on success, otherwise
`delimiter`, `bare quote`, `quote` or `field count`. `badRecord(result)`
counts nonblank logical records from one. It returns zero for success
or an invalid delimiter. Call `records(result)` only on success.
A failure in `readAll` discards all earlier rows and rejects access
to partial data.

For record-by-record processing use `openCsv(text, sep, width)`. This
returns the first record, an explicit end position or an error. Only
read `row(c)` when `available(c)` holds. `next(c)` advances without
changing the previous position. At the end `atEnd(c)` holds. On error
`issue(c)` contains the reason and `atEnd(c)` is false. Either terminal
position stays fixed under `next`. Previous successful records remain
readable, and the invalid record exposes no fields. Go's Reader.Read
can return some fields along with an error.

`inputOffset(c)` counts the UTF-8 bytes already consumed in the original
text. It includes skipped blank lines and both bytes of a CRLF. On a
quote error it includes the entire physical line containing that error.
For example, the first record in `\n🐢,a\r\nnext,b` ends at byte 9.
The oracle compares rows, offsets, errors and end states with Go on
every read. The package generator uses this cursor to check references
without building a table of every parsed row.

On a successful record `fieldLine(c, i)` and `fieldColumn(c, i)` give
one-based coordinates for field `i`, counting from zero. An opening
quote belongs to its field. The scanner keeps the original start for
each field in the current row. Position lookups scan the source prefix
on demand, so repeated lookups can be expensive. Negative indices or
indices past the record fail the contract. Every successful field is
checked against Go's FieldPos, including multiline data and trailing
empty values.

`writeAll(rows, 44, false)` uses LF. With `true` the writer drops CR
characters and writes CRLF for each LF, following Go. It quotes leading
Unicode whitespace and the PostgreSQL end marker. An empty record and
a single empty field both produce a blank line, which a reader skips.
These conversions are lossy. The implementation omits chunked I/O, comments,
lazy quotes, space trimming, mutable reuse and invalid
UTF-8. It stores text and records in memory. Large field counts and row
counts can incur quadratic copying with immutable vectors.

The generator reads the actual package references as three-column TSV.
The offline suite includes quoted separators and multiline descriptions,
a wrong field count, a missing package and an unterminated quoted field.
The Go reader oracle enumerates all inputs of up to five characters from
`a`, comma, double quote, carriage return and line feed. Other cases
include Unicode delimiters, NUL data, a long field and random records.

### Joining immutable vectors

For `type Numbers = Vec<Int>`, `Numbers_concat(a, b)` joins two Numbers
vectors in order. The JS implementation allocates one new frozen vector
and copies each element reference once. It leaves the inputs unchanged,
including when both arguments refer to the same vector. Repeated left
appends still copy the accumulated prefix. Prefer joining balanced chunks
for bulk construction.

Import the owning vector type to use its operation. Separate names
remain distinct even for equal element types. The
[compiler check](../../tests/library/math/vectors/check.sh) exercises
seven source views, private and missing imports, incompatible element
and vector names, nested vectors and a frozen 262,144-element result.

```sh
bash tests/library/math/vectors/check.sh /absolute/path/to/wvl
```

### Signed integer ordering

Import `Ints` from [IntOrder](../../stdlib/math/int_order.rs.wvl).
`collect(n, f)` calls a pure `fn(Int) -> Int` once per index from 0 up
to but excluding `n`. A negative length fails a precondition. Apply a
caller-chosen memory limit before collecting external counts. Another
named vector requires an explicit conversion. Use a bound accessor with
`collect` to avoid accumulating a large prefix by repeated single pushes.

`sorted(xs)` retains the input, returning it directly if already ordered.
For arbitrary inputs, merging compares the words directly without
subtracting, even at the signed endpoints. The algorithm needs
O(n log n) comparisons and logarithmic call depth. It joins disjoint
runs directly. For overlapping runs, groups of up to sixteen values use
ordinary appends, then balanced joins assemble the output. Frozen arrays
copy at joins, so worst-case cumulative copying is O(n log² n). Go's
in-place sort has different allocation behavior.

Call `index(xs)` after sorting. This checks `isSorted` in linear time.
Use this constructor to maintain the ordering invariant. The raw
record constructor alone cannot enforce it. `binarySearch(ix, x)`
returns `Search_position`, the first equal or insertion position, and
`Search_found`. `lowerBound` returns that same position. `upperBound`
returns the first position strictly greater, including the length for
a maximum key. Subtract the bounds for the multiplicity. `member`
tests presence. Each lookup uses logarithmically many comparisons.

The [scale check](../../tests/library/math/int_order/scale.mjs) compares
every sorted word, the original ordering and 74 searches for each of
five [Go inputs](../../tests/library/math/int_order/scale.go).
Cases are sorted, reversed, all equal, duplicate-heavy and mixed,
including both signed limits. Values cross JSON as decimal strings.
The routine test uses 65,536 elements per case. The following reproduces
the larger run with 1,048,576 per case on Node with a 256 KiB stack.

```sh
set -eo pipefail
out=$(mktemp -d)
wvl web IntOrder stdlib/math/int_order.rs.wvl -o "$out/order.mjs"
go run tests/library/math/int_order/scale.go 1048576 |
    node --stack-size=256 tests/library/math/int_order/scale.mjs "$out/order.mjs"
```

To include the same size in the full library gate set
`WVL_LIBRARY_SORT_SIZE=1048576`. This verifies JS vector support only.

### Sorting and searching

`sorted(xs)` uses the scalar order of TextSearch.compare. Pass
`values(view)` to restrict sorting to the visible portion of a TextSlice.
For a custom order, `sortedStableFunc(xs, cmp)` retains the original
order of equal items. The caller supplies a strict weak ordering as
a function returning a negative, zero or positive Int. `compact(xs)`
keeps the first element of each run of adjacent equal items. For example,
`compact(sorted(xs))` yields unique names in order. `compactFunc` takes
an equivalence predicate on the current and preceding values.

Construct a search index with `index(xs)` or `indexFunc(xs, cmp)`.
Both reject unsorted data. The index retains the immutable vector and
its comparator. `lowerBound(ix, key)` returns the first equivalent item's
position or the insertion position, including the length for keys after
the last item. `member(ix, key)` uses comparator equality. The constructor
makes a linear pass. Each lookup uses logarithmically many comparisons.
The stable merge sort uses logarithmic stack depth and O(n log n)
comparisons. It joins balanced chunks, limiting individual push operations
to chunks of at most sixteen values. As for IntOrder, copying costs
O(n log² n) in the worst case. A reversed pair of runs can be joined
directly only when the second run ends strictly before the first begins.
An equal boundary requires the left run's tie to appear first.
Compaction compares every element after the first to its original
predecessor, then joins the retained spans in a balanced tree with
O(n log n) worst-case copying.

The [scale test](../../tests/library/text/order/scale.mjs) compares
ordinary and custom sorting, adjacent compaction and binary searches
with [Go slices](../../tests/library/text/order/scale.go). The [Go
stable sort](https://github.com/golang/go/blob/go1.26.5/src/slices/sort.go#L33-L40)
uses scalar-count order in this test. Ties include distinct Unicode
strings with equal scalar lengths. The routine suite uses 8,192 values
per case. Set `WVL_LIBRARY_TEXT_SIZE=131072` for the larger run.
Both use a 256 KiB Node stack.

The [ledger generator](../../tests/library/generate/packages.rs.wvl) reads
the output of `go list std` and the coverage table through two explicit
reader grants. It scans the package input one line at a time with a
4,096-byte limit and rejects empty paths and embedded ASCII spaces,
tabs or carriage returns. It filters vendor and internal subtrees, orders and
compacts paths, and checks each reference by binary search before
writing the list through a separate output grant. A missing package,
module list or scope is reported at the physical line and byte column
in the TSV. Structurally malformed input reports the byte offset after
the physical line. No list is written when validation fails. Run it
offline with the following command.

```sh
bash tests/library/generate/packages.sh /absolute/path/to/wvl --check
```

The check compares the result to the host's C-locale sort, repeats with
unsorted duplicates and non-public paths, then requires a missing package
reference to fail without writing the list. The Go differential also
passes separately compiled Wavelet callbacks to compare distinct names
of equal scalar lengths, making stable tie handling observable.

### Explicit slice capacity

`fromVector(xs)` treats all elements as backing storage. A view records
its start, visible end and capacity bound. For example, if xs contains
four elements, `fullSlice(fromVector(xs), 1, 2, 3)` has length one and
capacity two. Reslicing it from zero to two exposes the next element.
Clipping it first would reduce capacity to one. Each operation returns
an immutable view. The ordinary vector exposes no spare capacity, and
this API models neither allocator growth nor mutable aliasing.

The Go oracle uses real two-index and three-index operations and checks
the results of both Clip and Clone. It also compares canSlice with Go
panics for out-of-range indices. Access uses the visible length.
The test runner separately checks that five invalid view operations
trigger Wavelet contract failures.

### Unicode tables

The [generator](../../tests/library/generate/case.go) calls the installed
Go Unicode API for each point. It packs the nonidentity intervals,
exceptions to ordinary two-member folds, and printable or graphic ranges. The
[generated Wavelet module](../../stdlib/text/case_data.rs.wvl) includes
the [Unicode notice](../../stdlib/text/UNICODE-LICENSE.txt).
The test suite regenerates it and requires an exact match.

```sh
go run tests/library/generate/case.go >.artifacts/case_data.rs.wvl
wvl format .artifacts/case_data.rs.wvl
cmp stdlib/text/case_data.rs.wvl .artifacts/case_data.rs.wvl
```

Examples include `equalFold("Σ", "ς")` and `equalFold("K", "k")`,
both true. `equalFold("ß", "ss")` and `equalFold("İ", "i")` are false.
The Go oracle checks every changed point and the surrounding points,
plus representative identity mappings and multi-scalar strings.
Locale-specific rules, normalization and multi-scalar expansion remain
outside this interface.

### Byte payloads

Use `bytePair` for the two lowercase hex digits of an octet.
`hexByte(s, i)` reads two hex digits starting at scalar index i and
returns −1 on failure. Neither operation imposes a UTF-8 check on a byte.

The Base64 flags, in order, select the URL alphabet and omission of
padding. Decoders take a third flag for strict trailing bits.
For example, `encodeHex("fbff", true, true, "bad")` returns "-_8".
`decodeHex("-_8", true, true, true, "bad")` restores "fbff". The same
input passed to decodeText returns "bad" because the bytes are invalid
UTF-8. These are whole-value APIs with intermediate hex allocations.
Streaming and custom alphabets remain open.

### Literal decoding

Use `validLiteral` for the Go literal grammar and `validQuotedText` when
the resulting bytes must also form UTF-8. For example, the literal
`"\xff"` is syntactically valid. Its `unquoteHex` result is "ff".
Its `unquote` result is the caller's fallback. In contrast, the bytes
in `"\xc3\xa9"` form the UTF-8 text "é". Hex output is lowercase
without separators and retains arbitrary byte values.

One deliberate difference follows the [rune literal grammar](https://go.dev/ref/spec#Rune_literals).
Go 1.26.5 [Unquote](https://github.com/golang/go/blob/go1.26.5/src/strconv/quote.go#L423-L436)
accepts an empty pair of single quotes. The Go parser rejects the same
source. The oracle uses go/parser.ParseExpr for this input and Wavelet
requires one character. This decision affects all four decoding queries.

### Conversion results

Parsing takes a caller-supplied fallback. The corresponding valid function
distinguishes bad input from a valid value equal to the fallback. This
interface omits Go's NumError details and saturation on overflow.
For example, `parseInt("-0x_80", 0, 8, 0)` returns −128, and
`formatUint(-1, 10)` returns the decimal spelling of 2⁶⁴−1. Upper-bit
conversion divides the unsigned word before multiplying so intermediate
values stay within the signed representation.

For every base from 2 to 36 and each width from 1 to 64 the oracle checks
both sides of the signed limits, the unsigned maximum and the first unsigned
overflow. A quantified law pairs two Int32 draws to generate all 64 bit
positions and checks both signed and unsigned spellings round-trip.
The smoke program also checks the minimum signed and maximum unsigned
values in every base on every text target.

One deliberate exception affects signed one-bit negatives. In Go 1.26.5,
[ParseInt](https://github.com/golang/go/blob/go1.26.5/src/internal/strconv/atoi.go#L171-L220)
can return −1 without error even for "-2" or "-5x". Wavelet rejects both.
The oracle checks this case using Go's 64-bit parser and an explicit range
of −1 to 0.

### Two-word integer arithmetic

The pinned XGo compiler
[registers both integer types](https://github.com/goplus/xgo/blob/80e3d6a1446e7d7715b4aa66e08684463747df8b/cl/builtin.go#L45-L46)
and [loads the ng package](https://github.com/goplus/xgo/blob/80e3d6a1446e7d7715b4aa66e08684463747df8b/cl/builtin.go#L83-L88).
[WideArithmetic](../../stdlib/math/wide.rs.wvl) uses WordArithmetic on
all nine scalar targets. Pass the operands as high and low Int bit
patterns in that order. For operands `(a, x)` and `(b, y)` the wrapped
sum has limbs `addHigh(a, x, b, y)` and `addLow(x, y)`. Use the same
arguments for the `sub` and `mul` pairs. Both halves use the original
operands. The wrapped results are identical for signed and unsigned
interpretations. `compareSigned` and `compareUnsigned` return −1, 0 or 1.
Only the top word changes interpretation.

For exact arithmetic, reject the result when the corresponding
`signedAddOverflow`, `signedSubOverflow`, `signedMulOverflow` or
`unsigned` variant returns true. The latter tests whether the result
fits 0 through 2¹²⁸−1. A signed product of magnitude 2¹²⁷ fits only
when negative. These flags are Wavelet helpers. The existing [PCG
consumer](../../stdlib/math/pcg.rs.wvl) intentionally uses the wrapped
values for its transition and skip operations. This API covers selected
operations on two words. It adds no new scalar representation, operator
overloads, division or arbitrary precision.

The [offline oracle](../../tests/library/oracle/wide.go) checks the
225 pairs formed from 15 edge values and 1,024 generated pairs with
Go math/big. The [optional XGo check](../../tests/library/xgo/wide/check.go)
runs the same 1,249 pairs through the actual signed and unsigned ng
methods. It adds 17,486 checks of wrapping operations and comparisons
outside the table total. The [script](../../tests/library/xgo/wide/check.sh)
checks all three upstream Go files against their pinned hashes before
an offline build. To fetch the optional source in a separate step and
test just the compiled web module, run the following from the root.

```sh
set -e
go mod download github.com/qiniu/x@v1.19.3
ng="$(go env GOMODCACHE)/github.com/qiniu/x@v1.19.3/xgo/ng"
out=$(mktemp -d)
wvl web WideArithmetic stdlib/math/{words,wide}.rs.wvl -o "$out/wide.mjs"
bash tests/library/xgo/wide/check.sh "$ng" "$out/wide.mjs"
```

For the optional reference in the regular gate, export
`WVL_LIBRARY_XGO_NG="$ng"`. Its default stays offline.

### PCG worker sampling

Use `Pcg` with `WordArithmetic` and `WideArithmetic` to reproduce Go's `math/rand/v2.NewPCG`.
Pass the seed words in high, low order. Each Wavelet Int carries a 64-bit
pattern, including negative values for words with the high bit set.
`uint64(hi, lo)` returns the next raw output. To consume it, compute
`nextHigh(hi, lo)` and `nextLow(lo)` from the original pair. For a
nonnegative raw draw count `k`, `advanceHigh(hi, lo, k)` and
`advanceLow(lo, k)` compose the affine transition by repeated squaring
modulo 2¹²⁸. Skipping costs logarithmic work. Negative skips fail a
precondition.

For a positive Int bound `n`, `int64n(hi, lo, n, budget)` returns a
choice in `[0, n)`. Use `drawCount` with the same arguments to advance
both seed words by the consumed raw draws, including rejected words.
Both functions return −1 for an invalid bound, a budget outside 1–256
or exhausted attempts. For seeds 1 and 3 and bound 4611686018427387905,
Go rejects the first draw. A budget of one fails. Two draws yield
3197655477946921881. Callers can retry the same seeds with a larger
budget if their partition permits it.

The [worker check](../../tests/library/math/pcg/check.sh) submits
16 jobs out of order to a three-slot Node pool. Each job starts at its
assigned offset, samples within eight raw draws and reports those eight
raw words. The test reassembles the 128 words, compares the choices
and counts against a single Go stream, replays the first and last jobs,
and rejects a one-word overlap. Partition by raw positions. Distinct
partitions do not imply statistical independence. This deterministic
sampler is unsuitable for secrets. LawSpec retains its own replay sequence.

On JS use `PcgBinary` with `ByteView` and `BinaryFixed` to exchange
checkpoints with Go. `marshalBinary(hi, lo)` emits exactly 20 bytes.
`appendBinary(prefix, hi, lo)` returns the prefix followed by those
bytes. The tag is the four bytes `pcg:`, then two 64-bit big-endian
words in high, low order. Both writers need State. Call
`unmarshalBinary(data, hi, lo)` for a whole byte string or
`readCheckpoint(window, hi, lo)` for one embedded frame. Test
`accepted(result)` before using `highWord(result)` and
`lowWord(result)`. Invalid lengths, tags and views preserve both input
words. Any pair of words is legal, so the format cannot detect a damaged
payload. It includes no stream position, check value or authorization.

The [direct oracle](../../tests/library/oracle/pcg_binary.go) tests
25 boundary pairs, 512 generated states, every truncated length,
each possible byte at each tag position, appended bytes and modified
payloads. The [Go driver](../../tests/library/math/pcg/frames/main.go)
also serializes a checkpoint before each of 16 consecutive eight-draw
partitions from seeds 1 and 3. A [Wavelet worker](../../tests/library/math/pcg/resume.rs.wvl)
receives only the checkpoint, returns eight big-endian words, and
appends its next checkpoint. Go checks the 128 words, restores every
returned state and compares the next draw. The pool resubmits the
first result to reproduce the second, refuses malformed frames with
empty replies, and replays the last case. Swapping the two output
state words must break both Go and worker continuation.

```sh
bash tests/library/math/pcg/check.sh /absolute/path/to/wvl
```

### Gregorian dates

[Calendar](../../stdlib/time/calendar.rs.wvl) uses integer days in
the proleptic Gregorian calendar, including year zero. Pass a year,
one-based month and one-based day to `dayIndex`. The supported indices
range from 0 at 0000-01-01 to 3,652,424 at 9999-12-31.
`unixEpoch()` returns the index of 1970-01-01. Subtract that value
to count days relative to the Unix epoch.

`calendarYear`, `calendarMonth`, `monthDay` and `yearDay` recover
calendar fields from the index. `weekday` counts from Sunday at zero
and `yearDay` from January 1 at one. Out-of-range dates, months or
indices return −1. `leapYear` returns false outside this year range.
Go Date normalizes inputs such as April 31. This library rejects
them. It does not read a clock, model historical calendar changes or
resolve a local time zone.

The [Go oracle](../../tests/library/oracle/calendar.go) compares month
boundaries and seeded dates against time.Date and UTC Unix seconds.
Set `WVL_LIBRARY_CALENDAR_CYCLE=1` to exercise six extra comparisons
on each of 146,097 days in a complete 400-year Gregorian cycle.
That raises the Calendar check from 6,662 to 883,244 comparisons.

### Fixed-offset timestamps

Include [Rfc3339](../../stdlib/time/rfc3339.rs.wvl) with Calendar and
Strconv. `valid(s)` checks the full timestamp. The three readers
`unixSeconds(s, fallback)`, `nanosecond(s, fallback)` and
`offsetMinutes(s, fallback)` return their respective fallback on any
failure. The offset is in minutes east of UTC. The seconds are signed
and the fraction is always nonnegative. For example,
`1969-12-31T23:59:59.000000001Z` has seconds −1 and fraction 1.

Pass both parts to `formatNano(seconds, nanos, offset)`.
`format(seconds, offset)` represents whole seconds.
`normalize(s)` preserves the instant and its fixed offset, removing
trailing fractional zeros and spelling a zero offset as Z.
All three return empty text on failure. The four-digit year restriction
applies after the offset shift. A local date near either limit can be
valid even when the same instant cannot be displayed in UTC.

This profile requires uppercase T and Z, two-digit clock fields and a
known zone. It accepts offsets from −23:59 through +23:59 and a decimal
point followed by one through nine digits when the fraction is present.
It rejects the [unknown local offset](https://www.rfc-editor.org/rfc/rfc3339#section-4.3)
`-00:00`, leap seconds, comma fractions and excess precision. The Go
fallback parser accepts some of these forms and may truncate fractions.
This module does not read a clock or convert named zones.

The [Go oracle](../../tests/library/oracle/rfc3339.go) compares all
2,879 minute offsets against time.Parse and Time.Format, exercises
both year boundaries, pre-epoch timestamps, every truncated prefix
of a full-length timestamp and a changed character in each position.
It marks stricter rejections independently.

### Signed durations

Use [Duration](../../stdlib/time/duration.rs.wvl) for intervals in signed
nanoseconds. Integer conversions and `truncate(ns, step)` discard the
fraction toward zero. `roundTo(ns, step)` breaks ties away from zero.
When a rounded value exceeds the signed range, it saturates at the
closest endpoint. Both operations preserve the original value for any
nonpositive step. `absolute` maps the most negative value to the largest
positive value. The [oracle](../../tests/library/oracle/duration.go) includes
both signed endpoints, random full-width integers and steps larger than
half the positive range.

For a trusted monotonic nanosecond sample use `deadline(now, interval)`.
This returns −1 on a negative sample, nonpositive interval or sum that
would overflow. `workerTimeoutMs(interval)` accepts only an exact whole
number of milliseconds between 1 and 2,147,483,647 and returns −1 on
failure. These Wavelet policy helpers preserve the host distinction
between invalid input and a zero timer that disables expiry. Neither
helper reads a clock or grants authority.

Run `bash tests/library/time/worker.sh /absolute/path/to/wvl` with Node
26. The [adapter test](../../tests/library/time/worker.mjs) passes the
computed cutoff to the actual ResourcePool and checks release one
nanosecond before expiry and retirement at equality. A worker thread
accepts an ordinary timeout, rejects invalid timing options and reports
expiry on a stalled operation. The deterministic pool test uses supplied
ticks. The live worker check makes no assertion about scheduler latency.

### Duration text

Include Strconv and Duration with
[DurationText](../../stdlib/time/duration_text.rs.wvl) on the six Text
targets. `durationText(ns)` emits Go's canonical string for the entire
signed range. The minimum spells `-2562047h47m16.854775808s`. Hours
always retain minutes and seconds. Below one second, the unit changes
among milliseconds, microseconds and nanoseconds.

Use `validExact(text)` to check a spelling and `parseExact(text, fallback)`
to obtain the signed nanoseconds. For a finite worker timer call
`timeoutMs(text)`. For example, `"1m.5s"` yields 60,500 milliseconds.
Negative, zero, oversized and inexact millisecond timers return −1.

The parser accepts an optional leading sign and either a single zero
or a sequence of decimal quantities with units. A quantity requires at
least one digit in total, before or after the optional decimal point.
It accepts up to 128 scalars. The [Go comparison](../../tests/library/oracle/duration_text.go)
includes the longest accepted input and precision boundary for each
unit. Both the micro sign and the Greek small letter mu are accepted.

| Unit | Maximum fractional digits |
| --- | ---: |
| ns | 0 |
| us, µs, μs | 3 |
| ms | 6 |
| s | 9 |
| m | 10 |
| h | 11 |

Each accepted decimal place represents an integral number of nanoseconds.
Extra digits fail even if zero. Go accepts more digits and uses floating
point for the fractional conversion. For example, Go 1.26.5 reads
`1.1ns` as one nanosecond. The [overflow law](../../tests/library/time/duration_text_bindings.rs.wvl)
also checks `-9223372036854775808ns9223372036854775808ns`. On this Go
version the unsigned sum wraps to zero. Wavelet rejects the overflowing
sum, preserving the distinction between an invalid interval and zero.

### Integer ranges

Use `rangeLength(8, 1, -3)` to get 3 and `rangeAt(8, 1, -3, 2)` to get 2.
The value at index zero is the start, provided the step points toward
the stop. Equal endpoints and steps in the opposite direction give an
empty range. `rangeHas` tests zero-based membership by index. `canRange`
rejects zero step and counts larger than 2⁶³−1. The length and access
operations fail their contracts on invalid ranges. Invalid indices
also fail the access contract.

On the JS record profile compile `RangeCursor` alongside `IntRange`.
Given `c = newRange(8, 1, -3)`, `current(advance(c))` is 5 and
`current(c)` is still 8. Use `more(c)` to test whether a current value
exists and `remaining(c)` for the number of elements including that
value. Reading an exhausted cursor fails its contract. Advancing it
again leaves it exhausted.

The XGo implementation uses machine-int arithmetic for its count and
can wrap when the endpoints span most of the signed range. Wavelet
splits the span before division and halves the displacement before
multiplication. The [offline oracle](../../tests/library/oracle/range.go)
uses Go math/big to check exact values even across signed extremes.
The [optional XGo oracle](../../tests/library/xgo/range.go) compares
each indexed value, exhaustion and count to the real iterator when
the upstream arithmetic fits. It makes 36,436 comparisons for IntRange
and another 36,436 for RangeCursor outside the table totals. To run it, supply the pinned source file. The runner
verifies its digest before compilation. No other files are fetched.

```sh
curl -fsSL https://raw.githubusercontent.com/qiniu/x/v1.19.3/xgo/range.go -o .artifacts/range.go
WVL_LIBRARY_XGO_RANGE=.artifacts/range.go bash tests/library/check.sh /absolute/path/to/wvl
```

### Binary64 conversion

`parseFloatBits(s, fallback)` returns the signed Int with the corresponding
binary64 bit pattern. For example, "0.1" yields 4591870180066957722
and "-0" yields −9223372036854775808. `validFloat` tests success.
`floatStatus` reports 0 for success, 1 for malformed syntax, 2 for finite
overflow and 3 for an input longer than 1,024 scalars including signs,
separators and exponent. All failures use the caller's fallback.
The package accepts explicit infinities and unsigned NaN, and preserves
the sign of an underflow to zero. It supplies no floating-point arithmetic,
binary32 conversion, custom precision or locale-dependent parsing.

Within that bound the decimal coefficient is retained in full as groups of
four decimal digits. Multiplication by powers of two or five moves the
decimal cut without host floating-point operations. A logarithm estimate
chooses the scale only. Actual leading bits set the final exponent.
Hexadecimal input keeps up to 60 leading bits and records whether any
discarded digit was nonzero. Both paths compare the discarded portion
against exactly one half and resolve ties toward an even significand.

`formatFloatBits(word)` uses XGo's shortest general decimal format.
Pass `TextSearch` and `Strconv` when compiling `FloatParse`.
The formatter constructs the exact binary value and both rounding
midpoints on one decimal scale. At each precision up to 17 digits it
checks the two neighboring decimals against those bounds. Even binary
significands include both midpoints. When two candidate decimals are
equally close the last digit must be even. For example, 108678236358137.625
formats as `1.0867823635813762e+14`. Exponents −4 through 5 use fixed
notation. Both zero signs survive. Infinities render as `+Inf` and `-Inf`.
All NaN signs and payloads render as `NaN`.

The oracle checks decimal and hexadecimal renderings for one pattern in
each finite exponent field, plus all isolated subnormal significand bits.
It also generates exact halfway values using Go integer powers, checks
both neighboring decimal values, and exercises a nonzero digit after
960 trailing zeroes. Numeric comparisons cross the JS test boundary as
decimal strings decoded to BigInt.

### Path handling

Use `validPath` before any normalization when checking an io/fs name.
For example, `clean("a/../b")` returns "b", but `validPath("a/../b")`
is false. Backslashes and colons are ordinary scalars here. Filesystem
access still needs a host grant and host-specific path checks. The
lexical helper cannot detect symbolic links or approve file access.

### Glob over a directory grant

Use `GrantGlob.glob(d, pattern, maxMatches)` with an active Directory,
the Files effect and modules TextSearch, SlashMatch, FileGlob and
GrantGlob. Check `FilesFound_error(result)`. An empty message with
zero paths is a valid result for a missing file or empty tree. Invalid
patterns and excess matches return an error with zero paths. A missing,
denied or revoked Directory fails at the grant boundary. The caller
owns its lifetime. No file contents are opened.

The grant snapshot contains only regular files. The host walks up to
64 levels of directories and 10,000 entries, ordering each directory
by UTF-8 bytes. The glob preserves that order. For example, matching
`*/*` under sibling directories `a` and `a-` visits `a/z` before
`a-/x`. Sorting the entire path string would reverse those two.
Each query scans the snapshot. Large immutable result vectors can cost
quadratic work. Bound the number of results for your consumer.

`FileGlob.compileGlob(pattern)` validates the components once for reuse
with `accepts(compiled, name)`. Each component uses [SlashMatch](#wildcard-matching).
A slash always separates components. Backslash escapes a character,
including a literal backslash. `**` matches one component. This profile
accepts only nonempty relative slash paths, rejects NUL, empty, `.` and
`..` components and limits the pattern to 65 components. This is
stricter than Go on unusual or noncanonical path spellings. Windows
volume rules and native separators are outside this POSIX test profile.

The [Go oracle](../../tests/library/oracle/glob.go) compares pattern
membership with fs.Glob over a synthetic filesystem. The
[grant test](../../tests/library/path/glob/check.go) compares 26 queries
on each of four trees, filtering Go results to regular files. It stages
the actual compiler and standard library, an empty directory and a
fixture with punctuation, multibyte and newline names. The checks also
require rejection of a revoked directory, a missing grant, a missing
root and a symlink in the tree. Grant errors are not treated as empty
matches. The 104 grant queries are separate from the table totals.

```sh
bash tests/library/path/glob/check.sh /absolute/path/to/wvl
```

### Wildcard matching

A star or question mark cannot consume a slash. An explicit character
class can match one. Escaped operators and ranges follow Go path syntax.
The matcher validates the entire pattern even after an early mismatch.

`matches("*??", "🐢")` is true on Go 1.26.5. The star can skip two bytes
and each following question mark consumes one continuation byte. Wavelet
keeps track of that offset without slicing a scalar. For a search that
must retry at scalar boundaries, use `matchesScalars`. It returns false
on this example. The Go oracle checks both variants on ASCII names and
patterns without stars, and checks the Go-compatible variant otherwise.
The scanner splits long inputs into balanced subproblems. Retrying long
fixed chunks after a star can still be quadratic. No filesystem access,
path normalization or directory traversal occurs.

## Tests

Use beta.12 or a matching rebuilt compiler, Node 26 and local target
toolchains. These tests use the installed Go library offline.
The Unicode data check expects Unicode 15.0.0, as shipped with Go 1.26.5.
The 59 modules have 390 laws and 668,021 direct comparisons altogether.

```sh
bash tests/library/check.sh /absolute/path/to/wvl
```

### Independent test groups

By default the runner executes all groups in their original order.
For CI, set `WVL_LIBRARY_GROUP` to one of the six names below in each
job. Each job builds the Go oracle, sets up any requested Hegel runtime
and owns its temporary files. No job needs output from another.
Use the same target and optional fixture settings for all six.

| Group | Checks and shared outputs kept together |
| --- | --- |
| `text` | Strings, paths, quoting, CSV, text ordering and package inventory |
| `scalar` | Integer operations, PCG, dates, durations, ranges and vector ordering |
| `streams` | Base64 text, path matching, globbing, binary64, copying, sections and buffered IO |
| `archives` | ZIP, JSON, zlib, gzip, PNG, tar, byte views and optional Natural Earth records |
| `binary` | Hex, fixed-width words, varints, binary Base64, the embedded page and MIME detection |
| `service` | URL queries, route history, HTTP, SQL, JSON iteration and replies, content negotiation and audit logs |

The following loop runs those same six jobs serially. Use separate
processes in CI if more cores are available. The catalog checks the
module assignment and the runner compares completed modules with the
selected list. An unknown or empty group exits with status 2. The
explicit name `all` is equivalent to omitting the variable.

```sh
set -e
for group in text scalar streams archives binary service; do
  WVL_LIBRARY_GROUP="$group" bash tests/library/check.sh /absolute/path/to/wvl
done
node tests/library/catalog.mjs --modules all
```

### Offline setup

For a clean offline checkout, use `git archive` and an already installed
compiler outside the archive. This example uses JS, Go for the reference
programs, Bash and standard Unix utilities. It requires no network, npm
install, Git metadata inside the unpacked tree or upstream fixtures.

```sh
seed=$(command -v wvl)
tree=$(mktemp -d)
git archive HEAD | tar -x -C "$tree"
(cd "$tree" && WVL_LIBRARY_TARGETS=js bash tests/library/check.sh "$seed")
```

To include the optional XGo and map checks in that archive, supply local
files using absolute paths. The [range source](#integer-ranges),
[line iterators](#xgo-line-iteration) and [Natural Earth archive](../encoding.md#inspect-the-layer)
are separate downloads. The runner checks their SHA-256 digests with
`shasum` and uses `unzip` for the two map files. The suite never fetches
these paths.

```sh
export WVL_LIBRARY_XGO_RANGE=/absolute/path/to/range.go
export WVL_LIBRARY_XGO_LINES=/absolute/path/to/osx.go
export WVL_LIBRARY_LAND=/absolute/path/to/ne_110m_land.zip
(cd "$tree" && WVL_LIBRARY_TARGETS=js bash tests/library/check.sh "$seed")
```

The optional `WVL_LIBRARY_ROUNDING=1` setting adds
[14,172 extra comparisons](../../tests/library/oracle/rounding.go) outside
the table totals. For each of the 2,046 normal exponent fields, the
generator selects two adjacent binary64 values and constructs their
midpoint exactly in decimal using powers of five or integer shifts.
The midpoint and one decimal quantum on either side must round to
the expected neighbor. At the tie, the even significand must win.
These 6,138 parser cases derive expected words directly from adjacent bit
patterns. Another 8,034 formatting cases compare with Go on each normal
power of two and each rounded power of ten from 10⁻³²³ to 10³⁰⁸, including
the adjacent binary64 word on both sides.

The [runner](../../tests/library/check.sh) checks the source format, runs
LawSpec with 512 trials and seed 42, requires the named law to fail on a
mutation, and compares the compiled web module against a Go oracle. Each scalar
smoke test separately runs on JS, TS, Go, BEAM, JVM and CLR. Wasm and native
executables currently lack Text. IntRange, PortableBits, VarintWord,
Duration, Calendar, Pcg, WideArithmetic and WordArithmetic also run on Wasm.
To include both native runners on Apple Silicon with the local
[Podman toolchain](../targets.md), set the image before running the suite.

```sh
export WVL_AMD64_IMAGE=localhost/lawspec-native-toolchain:ghc-9.14.1-amd64
```

The Linux x86-64 check uses emulation on this host. Set
`WVL_LIBRARY_TARGETS=js` for a shorter local iteration.
Set `WVL_LIBRARY_HEGEL=1` to execute the same laws through the JS Hegel
runner. This uses the local npm cache for @hegeldev/hegel 0.6.11.

For generated standalone law execution on every applicable target, use
`WVL_LIBRARY_PROFILE_LAWS=1`. JS already runs the law suite by default.
This option adds the generated laws after every non-JS smoke program.
It also repeats the lost-sign-bit mutation on every word target and
the broken UTF-8 boundary mutation on every text target. A nonzero exit
only counts as rejection when the message names both the intended target
and the expected failing law.

```sh
export WVL_AMD64_IMAGE=localhost/lawspec-native-toolchain:ghc-9.14.1-amd64
WVL_LIBRARY_PROFILE_LAWS=1 bash tests/library/check.sh /absolute/path/to/wvl
```

| Standalone target | Modules | Laws |
| --- | ---: | ---: |
| JS | 59 | 390 |
| TS, Go, JVM, CLR and BEAM, each | 22 | 135 |
| Wasm, arm64-macos and x86_64-linux, each | 8 | 49 |

Go differential comparisons exercise the web export of each module.
The standalone matrix exercises the listed laws directly on each runner.
Target counts include IntRange, Duration, Calendar, Pcg and four word modules on every target.

| Module | LawSpec tests | Negative control | Direct comparisons |
| --- | --- | --- | --- |
| TextSearch | [7 laws](../../tests/library/text/search.lawspec) | Treat a four-byte scalar as three bytes | [35,943](../../tests/library/oracle/search.go) |
| TextReplace | [6 laws](../../tests/library/text/replace.lawspec) | Append one extra replacement when the quota ends before the last boundary | [10,719](../../tests/library/oracle/replace.go) |
| Strconv | [8 laws](../../tests/library/text/strconv.lawspec) | Reject the representable lower bound | [89,692](../../tests/library/oracle/strconv.go) |
| SlashPath | [6 laws](../../tests/library/path/slash.lawspec) | Clean names before validation | [7,865](../../tests/library/oracle/slash.go) |
| EscapedText | [6 laws](../../tests/library/encoding/escaped.lawspec) | Change which query character becomes a plus | [9,053](../../tests/library/oracle/escaped.go) |
| TextParts | [5 laws](../../tests/library/text/parts.lawspec) | Add an extra empty-separator component | [7,001](../../tests/library/oracle/parts.go) |
| TextList | [6 laws](../../tests/library/text/list.lawspec) | Repeat each element once too often | [4,430](../../tests/library/oracle/list.go) |
| TextCase | [5 laws](../../tests/library/text/case.lawspec) | Use uppercase mapping for titlecase | [24,530](../../tests/library/oracle/case.go) |
| TextListCase | [3 laws](../../tests/library/text/list_case.lawspec) | Uppercase every scalar instead of the initial one | [648](../../tests/library/oracle/list_case.go) |
| TextQuote | [4 laws](../../tests/library/text/quote.lawspec) | Escape graphic spaces as nonprintable | [10,805](../../tests/library/oracle/quote.go) |
| TextUnquote | [5 laws](../../tests/library/text/unquote.lawspec) | Reject the largest byte escape | [5,268](../../tests/library/oracle/unquote.go) |
| PortableBits | [5 laws](../../tests/library/math/bits.lawspec) | Drop the high bit from unsigned shifts | [20,844](../../tests/library/oracle/bits.go) |
| SectionReader | [5 laws](../../tests/library/io/section.lawspec) | Move the cursor on an indexed read | [10,269](../../tests/library/oracle/section.go) |
| Zlib | [8 laws](../../tests/library/compress/zlib.lawspec) | Lose the prior checksum, miscount a stored block, accept a dictionary or ignore the declared window | [2,757](../../tests/library/oracle/zlib.go) |
| Png | [8 laws](../../tests/library/image/png.lawspec) | Lose row overhead, change Paeth tie order or skip IHDR checksum | [335](../../tests/library/oracle/png.go) |
| GzipWriter | [6 laws](../../tests/library/compress/gzip.lawspec) | Miscount the wrapper or reject the exact output budget | [191](../../tests/library/oracle/gzip_writer.go) |
| Archive | [14 laws](../../tests/library/encoding/archive.lawspec) | Ignore a descriptor size, omit a name size, reset a running CRC or ignore the gzip header CRC | 3,369 across [ZIP and CRC](../../tests/library/oracle/archive.go) and [gzip](../../tests/library/oracle/gzip.go) |
| TarWriter | [7 laws](../../tests/library/encoding/tar_writer.lawspec) | Permit duplicate names or refuse exactly fitting output | [253](../../tests/library/oracle/tar_writer.go) |
| Tar | [5 laws](../../tests/library/encoding/tar.lawspec) | Skip the header checksum or the payload budget | [201](../../tests/library/oracle/tar.go) |
| StructuredLog | [8 laws](../../tests/library/log/record.lawspec) | Ignore cancellation, reveal unlisted values or omit the newline from accounting | [1,562](../../tests/library/oracle/record.go) |
| JsonMarshal | [8 laws](../../tests/library/encoding/json_marshal.lawspec) | Accept an extra byte, skip key sorting or allow a non-number token | [1,949](../../tests/library/oracle/json_marshal.go) |
| JsonObject | [13 laws](../../tests/library/encoding/json_object.lawspec) | Forget a repeat, admit duplicate or unknown names or accept decimals for integers | [2,898](../../tests/library/oracle/json_object.go) |
| JsonDecoder | [8 laws](../../tests/library/encoding/json_decoder.lawspec) | Consume numeric lookahead or exceed the byte budget by one | [8,797](../../tests/library/oracle/json_decoder.go) |
| JsonFormat | [6 laws](../../tests/library/encoding/json_format.lawspec) | Accept an extra byte or discard trailing whitespace in Indent | [2,241](../../tests/library/oracle/json_format.go) |
| CopyPlan | [5 laws](../../tests/library/io/copy.lawspec) | Treat a short write as successful | [5,027](../../tests/library/oracle/copy.go) |
| ReadBlock | [7 laws](../../tests/library/io/read.lawspec) | Reject an exact minimum or an exact grant boundary | [12,816](../../tests/library/oracle/read.go) |
| Bufio | [5 laws](../../tests/library/io/bufio.lawspec) | Strip the wrong control byte before LF | [8,288](../../tests/library/oracle/bufio.go) |
| ByteView | [9 laws](../../tests/library/encoding/byte_view.lawspec) | Swap a byte order, ignore a prefix length or return the first overlapping match for lastIndex | 19,373 across [words](../../tests/library/oracle/byte_view.go) and [byte searches](../../tests/library/oracle/bytes.go) |
| HttpRoutes | [8 laws](../../tests/library/net/routes.lawspec) | Accept conflicting rules, choose by registration order or remove GET fallback for HEAD | [2,520](../../tests/library/oracle/routes.go) |
| MediaType | [8 laws](../../tests/library/net/media.lawspec) | Merge conflicting parameters or prefer quality over specificity | [7,171](../../tests/library/oracle/media.go) |
| ProblemRead | [8 laws](../../tests/library/net/problem_read.lawspec) | Ignore the transport status or title | [2,107](../../tests/library/oracle/problem_read.go) |
| HttpProblem | [7 laws](../../tests/library/net/problem.lawspec) | Replace the embedded status or accept an unrecognized status | [1,859](../../tests/library/oracle/problem.go) |
| SqlScan | [6 laws](../../tests/library/database/scan.lawspec) | Collapse empty text into NULL or accept a missing marker | [1,584](../../tests/library/oracle/scan.go) |
| LocalRoute | [6 laws](../../tests/library/net/local_route.lawspec) | Decode a slash in a path segment or drop the inherited query | [2,307](../../tests/library/oracle/local_route.go) |
| UrlQuery | [7 laws](../../tests/library/net/query.lawspec) | Emit unsorted keys or permit literal semicolons | [4,511](../../tests/library/oracle/query.go) |
| ContentType | [6 laws](../../tests/library/net/content_type.lawspec) | Read the MP4 version as a brand or examine byte 513 | [2,674](../../tests/library/oracle/content_type.go) |
| BinaryBase64 | [7 laws](../../tests/library/encoding/binary_base64.lawspec) | Ignore unused bits or exceed the byte budget | [27,400](../../tests/library/oracle/binary_base64.go) |
| BinaryHex | [6 laws](../../tests/library/encoding/binary_hex.lawspec) | Misread uppercase digits or allow a lone trailing digit | [4,869](../../tests/library/oracle/binary_hex.go) |
| BinaryFixed | [6 laws](../../tests/library/encoding/fixed.lawspec) | Reverse wire order or refuse the last complete window | [16,682](../../tests/library/oracle/fixed.go) |
| BinaryVarint | [5 laws](../../tests/library/encoding/varint.lawspec) | Reject a legal tenth payload carrying the top bit | [32,798](../../tests/library/oracle/varint.go) |
| VarintWord | [5 laws](../../tests/library/math/varword.lawspec) | Clear the sign marker on negative values | [10,832](../../tests/library/oracle/varword.go) |
| WordArithmetic | [5 laws](../../tests/library/math/words.lawspec) | Drop the high carry during binary division | [10,176](../../tests/library/oracle/words.go) |
| Base64 | [5 laws](../../tests/library/encoding/base64.lawspec) | Ignore unused bits in strict mode | [6,164](../../tests/library/oracle/base64.go) |
| FileGlob | [5 laws](../../tests/library/path/glob.lawspec) | Accept a parent directory in a relative pattern | [7,710](../../tests/library/oracle/glob.go) |
| SlashMatch | [5 laws](../../tests/library/path/match.lawspec) | Permit a question mark to consume a slash | [7,995](../../tests/library/oracle/match.go) |
| FloatParse | [8 laws](../../tests/library/text/float.lawspec) | Ignore nonzero trailing digits, change the exponent threshold or reverse decimal ties | [8,467](../../tests/library/oracle/float.go) |
| DurationText | [8 laws](../../tests/library/time/duration_text.lawspec) | Disable expiry on failure or remove one accepted microsecond spelling | [5,543](../../tests/library/oracle/duration_text.go) |
| Duration | [7 laws](../../tests/library/time/duration.lawspec) | Reverse exact ties, accept fractional milliseconds or disable expiry on overflow | [9,604](../../tests/library/oracle/duration.go) |
| WideArithmetic | [8 laws](../../tests/library/math/wide.lawspec) | Drop the low carry or reject the exact negative limit | [17,486](../../tests/library/oracle/wide.go) |
| PcgBinary | [6 laws](../../tests/library/math/pcg_binary.lawspec) | Duplicate the low word or allow trailing bytes | [7,434](../../tests/library/oracle/pcg_binary.go) |
| Pcg | [7 laws](../../tests/library/math/pcg.lawspec) | Alter the DXSM multiplier, bypass rejection or overlap job partitions | [11,386](../../tests/library/oracle/pcg.go) |
| Calendar | [6 laws](../../tests/library/time/calendar.lawspec) | Drop the four-hundred-year leap correction | [6,662](../../tests/library/oracle/calendar.go) |
| Rfc3339 | [8 laws](../../tests/library/time/rfc3339.lawspec) | Reverse the UTC adjustment or treat an unknown offset as UTC | [20,685](../../tests/library/oracle/rfc3339.go) |
| IntRange | [6 laws](../../tests/library/math/range.lawspec) | Accept the index immediately after the last element | [25,556](../../tests/library/oracle/range.go) |
| RangeCursor | [4 laws](../../tests/library/math/cursor.lawspec) | Leave the cursor in place after advancing | [2,922](../../tests/library/oracle/cursor.go) |
| Csv | [9 laws](../../tests/library/encoding/csv.lawspec) | Disable width checks, remove leading whitespace protection or count scalars in offsets or columns | [66,776](../../tests/library/oracle/csv.go) |
| IntOrder | [8 laws](../../tests/library/math/int_order.lawspec) | Skip equal elements or swap merged chunks | [11,393](../../tests/library/oracle/int_order.go) |
| TextOrder | [7 laws](../../tests/library/text/order.lawspec) | Reverse merge ties or skip equal elements in binary search | [15,685](../../tests/library/oracle/order.go) |
| TextSlice | [5 laws](../../tests/library/text/slice.lawspec) | Report length in place of view capacity | [1,939](../../tests/library/oracle/slice.go) |

Of the [56 method references](xgo-methods.tsv), Cap remains open for
ordinary vectors. The mapped analogue uses TextSlice. Integer conversion
has the fallback
semantics above. Index results count scalars unless named Byte.
Collection-returning functions require the JS vector profile. The table
records callable functions and their differences from the reference,
without implying support for method syntax.

Still open are locale-specific casing, other collection methods,
other floating-point conversions and wider package coverage.
The [Go target bindings](../go.md) provide additional Go-only calls.
