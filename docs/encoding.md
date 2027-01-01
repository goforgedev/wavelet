# Reading a map from bytes

A map layer can arrive as a ZIP file containing a shapefile. Give Wavelet the bytes and set limits before decoding. The readers make no network requests and never open or extract files.

## Try the checks

From the project root, run each command. A passing check prints `42`.

```
wvl exec ArchiveChecks.main stdlib/encoding/byte_view.rs.wvl stdlib/encoding/archive.rs.wvl tests/encoding/archive.rs.wvl
wvl exec ShapefileChecks.main stdlib/encoding/byte_view.rs.wvl stdlib/encoding/shapefile.rs.wvl tests/encoding/shapefile.rs.wvl
```

The archive checks cover stored files, three DEFLATE block types, CRC failures, unsafe and duplicate names, and a stream that expands beyond its declared length. The geometry checks include a polygon with a hole, broken part offsets, an open ring and exhausted budgets.

## Inspect a content type

Use `ContentType.detect(view(data))` to identify the kind suggested by
the first 512 bytes. The input view must be valid. The detector checks
signatures and control bytes. A successful match does not establish
that a file is complete or safe to display. Keep the declared media
type, parser checks and format limits in effect.

For a Reader grant, include `ByteView`, `ReadBlock`, `GrantRead`,
`ContentType` and `GrantContent`. Call `inspect(reader, expected)`
with the exact expected type, for example `"application/zip"`.
Inspect `Sample_kind(result)` and `Sample_matches(result)`.
A mismatch, an empty input or the generic binary fallback returns
no prefix. A match provides `Sample_prefix(result)`. These bytes
have already been consumed. The caller retains the rest of the
stream and closes the reader. See [compatibility and checks](beta13/library.md#content-type-detection).

## Base64 for binary payloads

Include `ByteView` and `BinaryBase64`. Choose `standard(raw, strict)`
for the `+/` alphabet or `urlSafe(raw, strict)` for `-_`. A raw scheme
omits padding on output and rejects `=` on input. Strict decoding
requires zero unused bits in the final digit. Both modes skip CR and LF.
Spaces, extra padding and data following a padded group are invalid.

On JS, `encode(v, scheme, maxBytes)` and `decode(v, scheme, maxBytes)`
use `State` and return a `Payload`. Inspect `Payload_error(result)`
before reading `Payload_data(result)`. Errors return empty bytes even
when an earlier group was valid. For example, `b"\xfb\xff"` produces
`b"+/8="` under `standard(false, true)` and `b"-_8"` under
`urlSafe(true, true)`. The output budget must be at least four or
three bytes respectively.

Use `encodedLen(n, scheme)` for exact output length, `decodedLen(n, scheme)`
for a bound on valid input or `scan(v, scheme, maxBytes)` for an exact
checked decoding length without writing. Negative lengths, signed
overflow or a rejected scan return −1. The output budget does not
bound the supplied input. See the [embedded asset test](beta13/library.md#binary-base64).

## Encode and decode hex bytes

Include `ByteView` and `BinaryHex`. The JS byte profile accepts every octet,
including invalid UTF-8. `encode(view(b"\xff\x00"), 4)` yields the ASCII
bytes `ff00`. `decode(view(b"Ff00"), 2)` produces the original two bytes.
Both return `HexData` and need `State` for the output buffer. Check
`HexPlan_error(HexData_plan(result)) == ""` before using `HexData_bytes(result)`.
The empty byte string can mean success or failure.

`scan(v, maxBytes)` checks decoding without allocating the output. The
byte budget must cover the entire potential result, even for malformed
input. The decoder checks for invalid views and short budgets before
scanning digits. Invalid input returns an error with a zero-based offset
relative to the view. An odd final digit is reported at its own position.
An invalid byte takes priority over a length error.

`decode` returns no bytes on any error. For diagnostics only, `decodePrefix`
also returns complete pairs before a syntax error, as Go does. Neither
call exposes any prefix on a budget or view error.
See [binary hex tests](beta13/library.md#binary-hex).

## Search a byte window

`ByteView.compare(a, b)` requires two valid views. It returns −1, 0 or
1 in unsigned byte order. Use `equal`, `hasPrefix` and `hasSuffix` for
Boolean checks. They return false on invalid views. The `index` and
`lastIndex` searches take a second view. The `indexByte` and
`lastIndexByte` searches take a single integer octet. These return
zero-based offsets relative to the first view, or −1 for an invalid
view, a missing match or an octet outside 0 through 255.

For an empty needle, the first match is at zero and the last match is
at the end of the view. All operations use raw bytes without UTF-8
decoding. See [Go comparison cases](beta13/library.md#byte-window-search)
for shifted windows and overlapping matches.

## Open the archive

`ByteView.view(bytes)` creates a window covering the full input. Call `Archive.unpack(v, maxEntries, maxBytes)` with limits on the number of files and their **combined uncompressed size**. It needs `{State}` to construct output bytes. Use `Archive.stored` with the same arguments to reject compressed files entirely. Bound the size of the incoming bytes separately. Decoding is synchronous and uses additional memory for the output and lookup tables.

Check `Index_error(index)` before using the result. An empty message means success. Any error discards the entire list, including earlier valid files. Find an entry by its exact `Entry_name` in `Index_members(index)`. Pass its `Entry_data` directly to the shapefile reader.

The default ZIP32 profile accepts contiguous local records in central directory order, stored members and [DEFLATE](https://www.rfc-editor.org/rfc/rfc1951) with fixed or dynamic Huffman codes or raw blocks. The reader checks local and central headers, payload lengths, backreferences and CRC‑32. It rejects encryption, data descriptors, split archives, archive comments, ZIP64 size markers and unsupported flags. Member names may contain ASCII letters, digits, dots, underscores, hyphens and path separators (`/`). Names are limited to 512 bytes. Empty components and components ending in a dot are rejected. File names are identifiers only. A valid CRC gives no assurance about who supplied a file.

For archives written by [Go archive/zip](https://pkg.go.dev/archive/zip#Writer.Create),
use `Archive.unpackDescriptors` with the same arguments and budgets.
This opt-in profile also accepts ZIP32 bit 3 with zero local size and CRC
fields. It checks the 12-byte descriptor or the 16-byte form with the
optional marker, including both lengths. The [interoperability tests](beta13/library.md#zip-data-descriptors)
cover both layouts. All readers still require the complete input view.

## Write a stored bundle

Use `Archive.Entry(name, data)` with a ByteView and add each item to an
`Entries` vector in output order. `Archive.storedSize(files, maxEntries,
maxBytes)` returns the exact total output size or −1 on invalid input.
The budget includes all headers and both copies of each name. Use the
same arguments with `Archive.packStored` in a function with `{State}`.
Check `Packed_error(result)` first. It is empty on success. Read the
complete ZIP from `Packed_data(result)`. A failure returns no bytes.

The writer applies the reader's name rules, checks every view and
rejects repeated names. Output is limited to 65,534 entries and fewer
than 4,294,967,295 bytes. Use much smaller limits for actual memory
budgets. The writer builds the whole output in memory. Many tiny files
can cost quadratic work as the manifest grows. Each member is a regular
0644 file with DOS date 1980-01-01 and time 00:00:00. There is no
compression, timestamp preservation, path extraction or filesystem
metadata lookup. See [Go interoperability](beta13/library.md#writing-stored-zip-files)
for a runnable example.

To validate bytes arriving in separate chunks, call
`Archive.crc32Update(previous, crc32IEEE(), window)` with an initial
value of 0. Each returned checksum is ready for the next update.
An invalid view or word returns −1. See the [streaming example](beta13/library.md#incremental-crc-32)
for two more polynomials and the real Reader check.

## Read and write zlib streams

Include ByteView, Archive and [Zlib](../stdlib/compress/zlib.rs.wvl) on
JS. Call `decode(v, maxBytes)` for a complete RFC 1950 stream. The
maximum decoded size must be between 0 and 1,048,576 bytes. Input may
contain up to 1,114,112 bytes. The reader accepts DEFLATE with a
32 KiB history window and no preset dictionary. It verifies the header,
the final block, the exact input span and the big-endian Adler-32.
`header(v)` checks only the two-byte header.

For streams that declare smaller histories use `decodeWindowed(v, maxBytes)`.
This accepts all eight window sizes from 256 through 32,768 bytes.
`windowSize(v)` reports that distance from a supported two-byte header
or −1 on a bad, unsupported or incomplete header. Both readers check
every backward distance against the declared history and against the
number of output bytes already produced. The decoded-size limit is
independent of that distance. A 256-byte history can produce far more
than 256 bytes.

For writing, `storedSize(n)` reports the exact size for 0 through
1,048,576 input bytes and returns −1 outside that range.
`encode(v, maxBytes)` checks that size against the output budget before
building a stream of uncompressed DEFLATE blocks. This guarantees
interoperability without reducing file size. Both operations require
State and return Archive.Packed. On failure `Packed_error` is nonempty
and `Packed_data` contains zero bytes. Successful empty input is valid.

Use `adler32(v)` directly or begin at 1 and call
`adler32Update(previous, v)` on successive windows. Either returns −1
for an invalid window. Updates also reject a prior state unless each
16-bit half is in the range 0 through 65,520. Adler-32 detects data
corruption and supplies no authenticity guarantee.
[Go interoperability checks](beta13/library.md#bounded-zlib-streams)
cover both directions.

## PNG sample data

Include ByteView, Archive, Zlib and [Png](../stdlib/image/png.rs.wvl)
on JS. `inspect(v, maxBytes)` validates just the signature and IHDR
including its CRC and returns a Header. The decoder works with 8-bit
noninterlaced images. Channels 1 through 4 represent grayscale,
grayscale with alpha, RGB and RGBA. Each pixel occupies consecutive
bytes in row order. Transparency is straight, so a zero alpha sample
retains its original color bytes.

`decodePng(v, maxBytes)` requires State. It takes a ByteView window and
a sample budget of 0 through 1,048,576 bytes. Check `Image_error`
before reading the width, height, channel count and `Image_pixels`.
Any error clears both the dimensions and the output bytes. The whole
file must fit in 1,114,112 bytes and at most 256 chunks. Each side
must fit in 1 through 4,096. Filtered data, including one additional
byte per row, must fit in 1,048,576 bytes. `sampleSize(w,h,c)` gives
the raw size for a supported layout and returns −1 otherwise.

The decoder checks all chunk CRCs, contiguous IDAT, a single complete
window-checked zlib stream, the exact row lengths and all five PNG
filter types. IEND must end the file. The decoder skips sRGB, bKGD,
pHYs, tIME, gAMA and tEXt metadata with supported lengths and placement.
It does not interpret or validate their values, apply color management
or preserve metadata. It rejects other chunks, including palettes,
tRNS and animation controls, and does not handle interlaced images.

`encodePng(w,h,c,samples,maxBytes)` checks the ByteView length and
output budget against `encodedSize(w,h,c)` before writing. The writer
uses filter zero, stored DEFLATE and one IDAT. It requires State and
returns Archive.Packed with zero bytes on error. The [sample checks](beta13/library.md#png-sample-checks)
exercise both directions with Go.

## Read a single gzip member

Call `Archive.gunzip(view, maxBytes)` with `{State}`. An empty
`Packed_error(result)` means `Packed_data(result)` contains the entire
payload. Every failure returns zero bytes, even after a complete
decompression with an incorrect checksum. For an early header and
declared-size check, `Archive.gzipDeclaredSize(view, maxBytes)` returns
the trailer's ISIZE or −1. The declaration alone cannot validate the body.

The input must contain exactly one RFC 1952 member. Optional extra data
and terminated name and comment fields are skipped. The last two are
limited to 511 bytes each. Optional header CRC, output CRC, exact size,
reserved bits and trailing data are checked. This profile requires the
output length to fit the 32-bit ISIZE field exactly. It does not support
wraparound or concatenation. Bound the input separately and keep output
budgets small. Both input and decoded bytes must fit in memory.
The [package check](beta13/library.md#reading-a-gzip-package) exercises
the LawSpec tarball without extracting its members.

## Write a single gzip member

Include ByteView, BinaryFixed, Archive, Zlib and
[GzipWriter](../stdlib/compress/gzip.rs.wvl) on JS. With State,
`GzipWriter.encode(view, maxBytes)` returns a Packed result.
Check `Packed_error` before using `Packed_data`. Invalid input or an
insufficient output budget yields no bytes. The input may contain
0 to 1,048,576 bytes. Stored DEFLATE emits uncompressed blocks, so
plan for more output bytes than input. Empty input takes 23 bytes.

`ordinary()` chooses OS 255, no timestamp and no optional fields.
For explicit metadata construct a `GzipHeader(modified, os, extra,
name, comment)` and call `encodeHeader(view, header, maxBytes)`.
Use Unix seconds in 0–4,294,967,295 with zero meaning unset, an OS
byte, and at most 65,535 extra bytes. The name and comment must each
fit in 511 Latin-1 bytes and contain no NUL. Empty fields are omitted.
The writer emits no header CRC. It includes the IEEE CRC-32 and
uncompressed size in the trailer. `encodedSize(inputLength, header)`
returns the exact size or −1 on invalid length or metadata.
`fits(view, header, maxBytes)` also validates the window and budget.
This [package check](beta13/library.md#writing-a-gzip-package)
exercises both the grant-backed writer and the Go reader.

## Inspect USTAR regular files

Include ByteView, Archive and Tar. Use `Tar.inspect(v, maxEntries,
maxBytes)` on an uncompressed byte view. For a `.tgz` input, validate
the gzip member first and wrap its returned bytes with `view`.
Limit the archive size separately from the total member payload budget.
Check `Listing_error(result)` first. A failure leaves `Listing_items`
empty. Each successful `Member` has a name, mode from 0 to 0777 and
a data view into the backing byte string. Large counts can cost
quadratic work when building immutable vectors and sets.

The reader accepts regular files (`0` or NUL) with the USTAR magic and
version, octal numeric fields, an unsigned header checksum and zero
padding. It requires at least two final zero blocks. Each name and any
prefix must satisfy the ZIP identifier rules above. Duplicate joined
names fail. Owner names and timestamps are not returned. Payloads
have no checksum in USTAR. The reader rejects base-256 numbers, GNU
and PAX extension records, links, directories, devices and special
permission bits. It never creates files or follows paths. The
[LawSpec package example](beta13/library.md#inspecting-ustar-files)
compares the listing against Go.

## Write USTAR regular files

Include ByteView, Archive, Tar and [TarWriter](../stdlib/encoding/tar_writer.rs.wvl)
on JS. Construct a `Tar.Members` vector with one `Member(name, mode, view)`
per file. `TarWriter.encode(files, modified, maxEntries, maxBytes)`
requires State and returns a Packed result. All errors return zero bytes.
The vector fixes file order. Use Unix seconds from zero to 8,589,934,591
for the shared timestamp. Owner and device IDs are zero and user and
group names are empty. Rebuilding from a listing normalizes metadata.

The writer enforces the reader's regular-file names and modes. Names
up to 100 bytes fit the name field. Longer names need a slash after
at most 155 prefix bytes with up to 100 bytes remaining. For a valid
name, `prefixLength` returns the prefix byte count or zero if unused.
It returns −1 for invalid names. Paths are case sensitive.
`encodedSize(files, modified, maxEntries)` returns the exact byte
count, or −1 if validation fails. `fits` additionally checks the
output budget. Count one 512-byte header per file, payloads padded
to 512 bytes, and two final zero records. Total output cannot exceed
1,048,576 bytes. The [package example](beta13/library.md#writing-ustar-packages)
passes the result to GzipWriter.

## Inspect the layer

`Shapefile.validate(v, maxRecords, maxPoints)` returns counts for the entire layer. Check `Summary_error` first. On failure, `Summary_offset` gives the byte offset reached by the scan. On success, `Summary_records`, `Summary_parts` and `Summary_points` describe the layer.

To walk the geometry one record at a time, use these steps.

1. Call `header(v)` and check `Header_error`.
2. Start at byte offset 100 with record number 1. Call `record(h, offset, number, remainingPoints)` and check `Record_error`. A null shape has zero parts.
3. For each zero-based index below `Record_parts(r)`, call `part(r, index)`. Each returned window contains `View_length(window) / 16` vertices. Keep parts separate so a hole never acquires a line connecting it to its shell.
4. Call `point(window, index)` and check `Point_valid`. The X and Y fields preserve the original binary64 bits in signed integers. For coordinates already in longitude and latitude, `microdegrees(Point_x(p))` gives millionths of a degree. A result outside ±180000000 signals an invalid longitude. Check latitude against ±90000000 separately.
5. Subtract `Record_points(r)` from the remaining budget, increment the record number and advance to `Record_next(r)`. Stop at the end of the input or at the record limit.

The reader implements the XY PolyLine and Polygon layouts from the [ESRI Shapefile Technical Description](https://www.esri.com/content/dam/esrisites/sitecore-archive/Files/Pdfs/library/whitepapers/pdfs/shapefile.pdf). It checks finite coordinates, enclosing bounds, part lengths, offsets and polygon closure. It preserves source order. Winding, topology, attribute tables, indexes, projection files and coordinate transformation remain outside this reader.

As an integration check, the [Natural Earth 110m land archive](https://naturalearth.s3.amazonaws.com/110m_physical/ne_110m_land.zip) decoded into seven members. Its `ne_110m_land.shp` layer contained 127 records, 128 parts and 5,143 vertices. The bundled checks use small local fixtures and work offline.

To repeat that check, save the linked archive locally and set
`WVL_LIBRARY_LAND` to its path. The runner checks the archive digest,
grants the [Wavelet probe](../tests/library/encoding/land.rs.wvl)
read access to that copy and checks all four counts. It also uses
[section reads](beta13/library.md#reading-a-section) to compare all 127
offsets and lengths from `ne_110m_land.shx` with the corresponding
record numbers and lengths in the geometry file. The companion index
is used by the test only. This exercises both
[byte orders](beta13/library.md#byte-order) through the real geometry reader.

```sh
WVL_LIBRARY_LAND="$PWD/ne_110m_land.zip" WVL_LIBRARY_TARGETS=js \
    bash tests/library/check.sh /absolute/path/to/wvl
```

The optional runner also uses `unzip` to stage just the two named
files from the digest-checked archive. The [window probe](../tests/library/encoding/land_windows.rs.wvl)
requests index entries for records 127, 1 and 64 and reads the first
52 bytes of each geometry record. The corresponding point counts
are 132, 13 and 9. The runner uses [GrantCopy.copyN](beta13/library.md#copying-a-prefix)
to copy 87,370 bytes. Truncating the last record interrupts only the
first lookup. These [file windows](beta13/library.md#independent-file-windows)
consume the bytes preceding each request without retaining them.

## Write and read JSON

[JsonWrite](../stdlib/encoding/json_write.rs.wvl) emits JSON string, signed integer and Boolean tokens. Use `quote(text)`, `decimal(n)` and `boolean(flag)`. The string writer escapes control characters, quotes and backslashes. The [turtle example](../tools/studio/json.rs.wvl) shows how to compose those tokens into a record and read it with [JsonStream](../stdlib/encoding/json_stream.rs.wvl).

The [Studio exercises](studio.md#json-lab) use the low-level `quoteWith`, `startWith` and `nextWith` functions. These accept a caller-supplied escape policy or hexadecimal step and can deliberately produce invalid results. For the usual JSON rules, use `quote`, `start` and `next`. To test a different hexadecimal step, pass it to every token read. The convenience functions `field`, `skip` and `complete` advance with the standard step.

## Build a typed JSON reply

[JsonMarshal](../stdlib/encoding/json_marshal.rs.wvl) builds objects and
arrays as data. The [Node service](../tests/library/net/query_host.rs.wvl)
uses it for success and error responses. On JS, include TextSearch,
TextReplace, TextParts, TextList, TextOrder, ByteView, JsonStream, JsonWrite
and JsonMarshal. Import Value, Values, Fields, Marshaled, put and marshal.

```rs
fn chapter(book: Text, number: Int) -> Marshaled
{
    let fields = put(Fields_empty(), "chapter", JInt(number));
    let all = put(fields, "book", JText(book));
    marshal(JObject(all), 1024)
}
```

Check `Marshaled_error(result)` before using `Marshaled_text(result)`.
The latter is empty on failure. Add values with `Values_push`, starting
from `Values_empty()`, and wrap the vector with `JArray`. Other values
include `JNull()`, `JBool(flag)` and `JNumber(decimalText)`. The last
requires an entire JSON number without surrounding whitespace, preserving
the exact decimal text. Duplicate field names fail during serialization.

The byte budget includes punctuation and escapes. The writer allows
64 container levels and 4,096 entries in each array or object. Bound the
input separately, since a single escaped string can grow before the
writer checks its encoded size. See [the Go comparisons](beta13/library.md#typed-json-replies)
for the string policy and limitations.

## Compact or indent one JSON value

Use ByteView, JsonStream and [JsonFormat](../stdlib/encoding/json_format.rs.wvl).
Call `compact(v, maxBytes)` or `indent(v, prefix, unit, maxBytes)`.
For example, `indent(view(raw), "", "  ", 8192)` uses two spaces per
level and limits the UTF-8 result to 8 KiB. An empty
`Formatted_error(result)` indicates success. On success,
`Formatted_text(result)` returns the whole transformed value and
`Formatted_offset(result)` gives the number of input bytes consumed.
On failure, text is empty and the offset is relative to the input view
at the reported error or token. The output limit covers the resulting
UTF-8 bytes. Limit input and style strings separately.

`validJson(v)` checks exactly one scalar-valid JSON value and whitespace
through the end of the view. It uses the compact formatter and can
allocate intermediate strings. All three functions reject nesting deeper
than 10,000 containers, malformed UTF-8 and isolated surrogate escapes.
See [Go comparison cases](beta13/library.md#formatting-json-data) for
the Unicode difference and exact whitespace behavior.

## Index a JSON object

Include ByteView, JsonStream and [JsonObject](../stdlib/encoding/json_object.rs.wvl)
on JS. Use `parse(v, limit)` for the last value under each decoded name
or `parseUnique(v, limit)` to reject repeated names. Both validate the
whole input once. Only immediate members enter the index. Names are
case-sensitive and escape sequences are decoded before comparison.
`JsonStream.field` keeps its original first-match behavior.

Require `issue(o) == ""` before using the result. Compare `count(o)`
with `distinct(o)` or inspect `occurrences(o, key)`. `lookup(o, key)`
returns the first token of the selected value in its original document.
A missing name yields ObjectEnd. A present null yields NullValue.
`rawValue(o, key)` returns the original bytes of the selected value as
a view, empty for a missing name. The index retains the underlying input.

For a required signed integer member use `signedInteger(o, key)` and
check `Integer_error(result)` before reading `Integer_value(result)`.
Accept the full Int64 range and negative zero. Reject `1.0`, `1e0`,
quoted digits, missing and null values. This leaves the separate exact
decimal conversion in `JsonStream.integer` unchanged.

Use `matches(o, rules)` for closed records. Supply up to 256
`Rule(name, kind, optional)` values in a `Rules` vector. Use
`TextField()`, `BoolField()` or `IntField()` for string, Boolean or
signed Int64 members. Optional means the member can be absent.
Present nulls, unexpected fields, repeated names and duplicate rules
all fail. For example, this accepts only an object with one Boolean
member named `today`. Check its actual value separately.

```text
let rules = Rules_push(Rules_empty(), Rule("today", BoolField(), false));
matches(o, rules)
```

The member limit ranges from 0 to 256 and counts repeats. The entire
view must fit in 1,048,576 bytes. Maximum depth is 10,000 containers.
Reject invalid UTF-8, unpaired surrogate escapes and extra input beyond
whitespace. Errors leave no members visible. See the
[Go comparison](beta13/library.md#indexing-json-members) and the
[audit reader](../tests/library/log/grant/audit.rs.wvl).

## Iterate JSON values

Include ByteView, JsonStream and [JsonDecoder](../stdlib/encoding/json_decoder.rs.wvl)
on JS. Start with `decodeAt(v, 0, maxBytes)`. If `ready(m)` holds,
`Message_raw(m)` is a view of one complete JSON value, preserving
escapes, spaces, repeated keys and the exact number spelling.
`Message_start(m)` and `inputOffset(m)` are inclusive start and exclusive
end byte offsets relative to v. Pass the same window with the end offset
to `decodeAt` for the next value. The byte budget is 0–1,048,576 per
value, including internal whitespace. Leading whitespace is skipped.

For example, the two values in `[1]true` end at 3 and 7. The two
values in `01` are 0 and 1. For single-document validation use
`JsonFormat.validJson`. On `exhausted(m)`, stop reading. On any other
non-ready result, `Message_error(m)` describes the failure. Neither
case exposes a partial value or moves the previous offset forward.
Require valid UTF-8, paired surrogate escapes and a maximum nesting
depth of 10,000. A view retains its backing bytes. See the
[Go comparison](beta13/library.md#iterating-json-values).

## Iterate values from a JSON Reader

Use [GrantJson](../stdlib/encoding/grant_json.rs.wvl) with ByteView,
JsonStream and JsonDecoder on the JS grants profile. The caller supplies
a Reader, Streams and State. `begin(r, maxValue, maxInput, chunk)`
returns a Packet. Inspect `Packet_item(p)` using the same JsonDecoder
operations as for a byte view. Each raw view holds just that value.
After a successful value call `advance(r, p)` using the same grant.
A Packet already at EOF or in error stays terminal. Close the Reader
when finished, even if stopping early. The API does not check that a
caller used the same Reader for successive calls.

The value budget is 0–1,048,576 bytes. The total budget is
0–33,554,432 bytes and includes whitespace. The requested transfer size
is 1–65,536 bytes. A Reader may return fewer bytes. The decoder can
read ahead by a chunk, up to one byte past the total budget to detect
extra input. Do not interleave unrelated reads. The reported offset
is logical and excludes trailing whitespace. Keep the Packet to retain
unconsumed bytes, including numeric lookahead. A malformed record
exposes no partial data. The [reply example](beta13/library.md#reading-adjacent-json-from-grants)
compares the accepted prefix and logical offsets with Go.

## Read JSON Lines on granted streams

Include ByteView, JsonStream, JsonFormat, Bufio, GrantLines and
[JsonLines](../stdlib/encoding/json_lines.rs.wvl) in a JS grants
program. Call `begin(reader, lineLimit)` and use `ready(row)` before
reading `Row_text(row)`. It contains compact JSON without a terminator.
After processing that value, call `advance(reader, row)`. Keep the
same Reader throughout and use the returned row for the next operation.
The scanner can read ahead. The caller owns and closes the grants.

An empty stream is valid. Blank lines, a UTF-8 BOM, unfinished values,
invalid scalar sequences and multiple values on one line are errors.
LF and CRLF are supported, and the last value may omit its terminator.
Each physical line must fit the scanner limit of 1 to 1,048,576 bytes,
including its terminator. An unterminated last line must be shorter than
that limit so the scanner can discover EOF. `done(row)` indicates clean
EOF. On failure check `Row_error(row)`. Record numbers begin at one.
Byte offsets begin at zero. `Row_start` identifies the start of the
line. `Row_offset` gives the next logical input position, the parser's
error position or the start of an overlong line.

For a compacted transfer call `copyLines(reader, writer, lineLimit,
recordLimit, maxBytes)`. The last two limits range from zero through
33,554,432. Count one LF per output record. The result reports
`records`, `written`, `offset` and `error`. A failed record or
exceeded budget leaves the complete earlier prefix in the Writer.
Discovering a record count overflow can read one more line. Runtime
I/O failures can interrupt a write. The [Go differential check](beta13/library.md#json-lines-on-granted-streams)
exercises real grants and limited transfer sizes.
