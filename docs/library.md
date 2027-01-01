# Wavelet library coverage and design

Use Go's [standard packages](https://pkg.go.dev/std) and [toolchain](https://go.dev/doc/cmd) as the functional baseline. A package entry below records demand. Each operation still needs a checked signature, defined semantics, supported profiles and evidence from those profiles. The [target matrix](targets.md) qualifies a scalar language profile. It does not qualify the whole library.

The [portable library checks](beta13/library.md) cover selected
[Go operations](beta13/go-references.tsv) and map individual
[XGo method references](beta13/xgo-coverage.tsv) to tested Wavelet
functions. Word operations, [two-word integer arithmetic](beta13/library.md#two-word-integer-arithmetic),
[varint octets](beta13/library.md#variable-length-integers),
[integer ranges](beta13/library.md#integer-ranges),
[Gregorian dates](beta13/library.md#gregorian-dates),
[PCG worker sampling](beta13/library.md#pcg-worker-sampling)
and [signed durations](beta13/library.md#signed-durations)
run across the nine-target profile. The six text targets support
[fixed-offset timestamps](beta13/library.md#fixed-offset-timestamps),
[duration text](beta13/library.md#duration-text), signed and unsigned integer
conversion and [binary64 parsing and shortest formatting](beta13/library.md#binary64-conversion).
[Stable sorting, compaction and binary search](beta13/library.md#sorting-and-searching)
use the JS vector profile. [IntOrder](beta13/library.md#signed-integer-ordering)
uses [typed vector concatenation](beta13/library.md#joining-immutable-vectors)
to sort signed integers and search duplicate runs on that profile.
The [text pipeline](beta13/library.md#text-pipeline) also checks
Unicode splitting, uppercase mapping, stable sorting and compaction
together.
The package inventory generator uses the text operations, [grant-backed line scanning](beta13/library.md#buffered-line-input)
with [XGo line iteration tests](beta13/library.md#xgo-line-iteration)
and [strict CSV and TSV handling](beta13/library.md#csv-and-tsv)
to validate the coverage table. The shapefile reader uses
[big-endian and little-endian reads](beta13/library.md#byte-order)
in the same [geometry records](encoding.md#inspect-the-layer).
[Fixed-width writers](beta13/library.md#byte-order) support both orders
for byte windows, appends and buffer construction on JS. The worker pool
uses these to [exchange PCG checkpoints with Go](beta13/library.md#pcg-worker-sampling).
Archive also checks [data descriptors](beta13/library.md#zip-data-descriptors)
from the standard Go ZIP writer and [writes stored bundles](encoding.md#write-a-stored-bundle)
with an exact output budget. [Incremental CRC-32](beta13/library.md#incremental-crc-32)
can check byte windows as they arrive. [Zlib](encoding.md#read-and-write-zlib-streams)
reuses the bounded inflater and checks each full stream with Adler-32.
[PNG](encoding.md#png-sample-data) reads and writes noninterlaced
8-bit samples with explicit input and output limits.
[Single-member gzip reading](beta13/library.md#reading-a-gzip-package),
[stored gzip writing](beta13/library.md#writing-a-gzip-package)
[USTAR inspection](beta13/library.md#inspecting-ustar-files) and
[USTAR writing](beta13/library.md#writing-ustar-packages) rebuild the
LawSpec package in the optional interoperability check.
[JSON compaction and indentation](beta13/library.md#formatting-json-data)
preserve the spelling of its manifest tokens. [JSON iteration](beta13/library.md#iterating-json-values)
retains raw value bytes and offsets across adjacent roots.
[Granted JSON decoding](beta13/library.md#reading-adjacent-json-from-grants)
feeds multi-line HTTP responses to the audit logger. [JSON Lines](beta13/library.md#json-lines-on-granted-streams)
reads the real Go comparison stream through bounded grants.
[Directory globbing](beta13/library.md#glob-over-a-directory-grant)
checks ordered regular-file matches across the compiler and stdlib trees.
[Byte window search](encoding.md#search-a-byte-window) supports the
package readers and checks source line positions against Go.
[UTF-8 byte windows](#utf-8-byte-windows) support streaming prefixes,
reverse decoding and explicit recovery from malformed input on JS.
[Binary hex](encoding.md#encode-and-decode-hex-bytes) transports arbitrary
byte strings for the integer oracle and the Wasm section inspector.
[Binary Base64](encoding.md#base64-for-binary-payloads) reads and writes
generated browser scripts and linked assets in interoperability tests.
[Content type detection](encoding.md#inspect-a-content-type) identifies
headers from a byte window or a bounded Reader grant.
[URL query values](beta13/library.md#url-query-values) preserve duplicate
keys and canonicalize links shared by browser history and the Node host.
[Local route resolution](beta13/library.md#local-route-resolution)
preserves escaped path components and distinguishes query-only changes
from fragment navigation. [HTTP route dispatch](beta13/library.md#http-route-dispatch)
checks route conflicts, captures named segments and computes the allowed
methods for the Node service. [MIME parameters](beta13/library.md#mime-media-types)
support bounded JSON media preference checks. [Typed JSON replies](encoding.md#build-a-typed-json-reply)
use ordered keys, escaped values and explicit output limits.
[HTTP problem replies](beta13/library.md#http-problem-replies) pair
a recognized error status with its JSON body on an opt-in service path.
The [paired reader](beta13/library.md#read-http-problems) checks the exact
shape and can compare the body status with the transport.
[Nullable SQL scans](beta13/library.md#nullable-sql-scans) distinguish
SQL nulls from empty strings using an explicit projection.
[SQLite row pages](beta13/library.md#bounded-sqlite-pages) apply
that projection to borrowed query results with explicit row limits.
[Structured logging](beta13/library.md#structured-logging) consumes
these checked replies through Reader and Writer grants. Its tests cover
attribute masking, level thresholds, cancellation and byte budgets.

## What to reuse

### Go+ and the Go ecosystem

Go+ now uses the XGo name. At [80e3d6a](https://github.com/goplus/xgo/tree/80e3d6a1446e7d7715b4aa66e08684463747df8b), the [compiler's builtin registry](https://github.com/goplus/xgo/blob/80e3d6a1446e7d7715b4aa66e08684463747df8b/cl/builtin.go) resolves familiar operations to actual packages. It binds printing through fmt and exposes existing string functions as methods. The [test class](https://github.com/goplus/xgo/blob/80e3d6a1446e7d7715b4aa66e08684463747df8b/test/classfile.go) delegates to Go's testing.T. [Tooling metadata](https://github.com/goplus/xgo/blob/80e3d6a1446e7d7715b4aa66e08684463747df8b/doc/tooling-conventions.md) connects a source name, generated implementation and imported type information. The separately versioned [LLGo library](https://github.com/goplus/lib/tree/f4ac4413096c01319501ad305fc5aa7b3a6c621d) has target-specific C representations and Python wrappers.

The [Go target](go.md) now calls 90 functions across math/bits, strings, path, unicode, unicode/utf8, net/url, html, regexp and strconv. Use typed foreign declarations to call the target's real library when contracts match. Keep one source-level signature and link it to each host implementation. For example, Go strings can hold invalid UTF-8 and Go indexing uses byte offsets. Wavelet Text operations use scalar indices. Expose byte offsets explicitly, check encoding at the boundary and compare results on non-ASCII, empty and invalid inputs. Preserve aliases and source locations in diagnostics. An API that depends on machine width needs checked conversions on each architecture.

### Blood

The [standard library layout](https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/std/README.md) separates collections, formats, services and tooling. [Services](https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/docs/guide/effects.md) make a dependency explicit. The [in-memory filesystem](https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/std/test/memfs.blood) illustrates replacing an OS dependency in tests. For Wavelet, keep a typed file or clock interface with host grants and deterministic test implementations. Run the same contract against both. Use maintained system libraries for host functionality before considering a new file format, parser or database engine.

[Gen](https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/std/gen.blood) shares a stream of choices across nested generators. [Tape](https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/std/tape.blood) distinguishes exploration, candidate shrinking and strict replay. The [property runner](https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/pkg/verify/pbt.blood) replays saved cases before fresh trials. The [verification package](https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/pkg/verify/README.md) reuses a model across comparison, exploration, conformance and liveness checks. Its shrinker keeps the failure identity stable. These are useful semantics even when the implementations use different runtime services.

Wavelet's [property API](../stdlib/lawspec/property.rs.wvl) and [LawSuite](../stdlib/lawspec/suite.rs.wvl) now share decisions, counts and replay in a single pass over the original trials. A guard can reject a draw. The campaign fails as incomplete when no draw was accepted. A reduced failure must still violate the predicate inside its domain. The [project example](../examples/lawspec/property.rs.wvl) exercises a typed first-class predicate. A test target can fail on a counterexample without a handwritten test runner.

The next extension is a versioned choice trace for structured values. Store the property identity, input generator version, source identity, bounds and draw sequence. Reject a replay when a choice is out of range or remains unused. Shrink only while the original failure persists. For stateful tests, derive valid commands from the independent reference state, recompute the legal suffix after removal and preserve rejected counts. Replay saved failures before new trials. The current Int runner shrinks scalar inputs. Generated multi-argument tests still need trace replay and shrinking. Exhaustive coverage, sampled checks and proofs stay separate.

### Rattle

The [Rattle library](https://github.com/anthropics/rattle/tree/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/library) separates core operations, allocation and host facilities. The [backend refinement statement](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/compiler/backend/refinement/README.md) relates intermediate behavior to a particular machine and OS model. Foreign calls fall outside that theorem. The [trust inventory](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/docs/THREAT_MODEL.md) identifies the kernel, front end, contracts, machine model, driver and build assumptions.

For Wavelet, record compiler seed, generated rule comparison, actual runner, host dependencies, architecture, emulation and negative controls separately. An identical rebuild establishes reproducibility with that seed. A Z3 result concerns the supplied formula. A foreign binding requires a test of the real artifact, including errors and lifetime. None of these alone proves the executable correct. Rattle is an unmaintained research preview. This review uses its published design as a reference.

## Work by capability

| Area | Present evidence | What is still needed |
| --- | --- | --- |
| Values and containers | Checked Int, Bool and Unit in the nine-target profile. Text, vectors, maps and variants on the richer JS path | Shared representation laws, comparable iteration behavior, checked conversions, allocation limits and equivalent errors on every runner |
| Formats | ByteView, JsonStream, JsonObject, JsonDecoder, JsonWrite, JsonMarshal, JsonFormat, Archive, Zlib, Png, Tar, Shapefile, Csv, BinaryVarint and focused tests | Streaming APIs, malformed input corpus, compatibility fixtures, full compression and encoding support |
| I/O and networking | Node process and shared-library calls, browser asset requests, [exact and bounded reads](beta13/library.md#exact-and-bounded-input), [prefix copies](beta13/library.md#copying-a-prefix), line scanning, [independent file windows](beta13/library.md#independent-file-windows) and [section seeks](beta13/library.md#reading-a-section) in memory | Direct positioned file I/O, cancellation, HTTP server callbacks, TLS through established libraries, SQL drivers, connection lifetime and error mapping |
| Concurrency | Browser event loop and retained application state | Concurrent task and channel semantics, cancellation, backpressure, race tests and deterministic scheduling |
| Browser | Typed imports, UI data, resource lifetimes, optional JS/TS bundling | Complete Wasm browser support, structured emission for remaining target templates, tested disposal across providers |
| Testing | Property targets, scalar shrink and replay, LawSpec unit graph, sample and proof commands | Structured generators and shrinking, state machines, fuzz corpus, coverage, benchmarks, race detection and portable test discovery |
| Tooling | Project manifests, compilation, formatting, diagnostics, release and package checks | Go-equivalent package resolution, docs, vetting, tracing, profiling, cross-compilation and end-user installation on supported hosts |

For each new package, compare a Wavelet call with the platform implementation, include at least one failing input and replay the same corpus on other supported targets. Where a browser has no direct OS capability, declare the injected provider or return an explicit unsupported result. Availability of a system library alone is insufficient evidence.

## Go package inventory

The Go 1.26.5 installation on macOS arm64 lists 176 public standard package paths after excluding internal and vendored packages. The list is host-specific. Generate it on other supported systems to identify platform-only differences.

```sh
go list std | grep -Ev '(^|/)(internal|vendor)(/|$)' | LC_ALL=C sort
```

```text
archive/tar
archive/zip
bufio
bytes
cmp
compress/bzip2
compress/flate
compress/gzip
compress/lzw
compress/zlib
container/heap
container/list
container/ring
context
crypto
crypto/aes
crypto/cipher
crypto/des
crypto/dsa
crypto/ecdh
crypto/ecdsa
crypto/ed25519
crypto/elliptic
crypto/fips140
crypto/hkdf
crypto/hmac
crypto/hpke
crypto/md5
crypto/mlkem
crypto/mlkem/mlkemtest
crypto/pbkdf2
crypto/rand
crypto/rc4
crypto/rsa
crypto/sha1
crypto/sha256
crypto/sha3
crypto/sha512
crypto/subtle
crypto/tls
crypto/x509
crypto/x509/pkix
database/sql
database/sql/driver
debug/buildinfo
debug/dwarf
debug/elf
debug/gosym
debug/macho
debug/pe
debug/plan9obj
embed
encoding
encoding/ascii85
encoding/asn1
encoding/base32
encoding/base64
encoding/binary
encoding/csv
encoding/gob
encoding/hex
encoding/json
encoding/pem
encoding/xml
errors
expvar
flag
fmt
go/ast
go/build
go/build/constraint
go/constant
go/doc
go/doc/comment
go/format
go/importer
go/parser
go/printer
go/scanner
go/token
go/types
go/version
hash
hash/adler32
hash/crc32
hash/crc64
hash/fnv
hash/maphash
html
html/template
image
image/color
image/color/palette
image/draw
image/gif
image/jpeg
image/png
index/suffixarray
io
io/fs
io/ioutil
iter
log
log/slog
log/syslog
maps
math
math/big
math/bits
math/cmplx
math/rand
math/rand/v2
mime
mime/multipart
mime/quotedprintable
net
net/http
net/http/cgi
net/http/cookiejar
net/http/fcgi
net/http/httptest
net/http/httptrace
net/http/httputil
net/http/pprof
net/mail
net/netip
net/rpc
net/rpc/jsonrpc
net/smtp
net/textproto
net/url
os
os/exec
os/signal
os/user
path
path/filepath
plugin
reflect
regexp
regexp/syntax
runtime
runtime/cgo
runtime/coverage
runtime/debug
runtime/metrics
runtime/pprof
runtime/race
runtime/trace
slices
sort
strconv
strings
structs
sync
sync/atomic
syscall
testing
testing/cryptotest
testing/fstest
testing/iotest
testing/quick
testing/slogtest
testing/synctest
text/scanner
text/tabwriter
text/template
text/template/parse
time
time/tzdata
unicode
unicode/utf16
unicode/utf8
unique
unsafe
weak
```

## UTF-8 byte windows

[Utf8Bytes](../stdlib/encoding/utf8.rs.wvl) reads [ByteView](../stdlib/encoding/byte_view.rs.wvl)
windows of arbitrary bytes. Import the two modules to inspect incomplete
input before asking a reader to consume it.

```rs
module ReadRune

import ByteView (view, window)
import Utf8Bytes (Decoded, decodeRune, fullRune)

export main

fn main() -> Int
{
    let v = view(b"\xf0\x90\x80\x80");
    if fullRune(window(v, 0, 3)) { -1 } else { Decoded_code(decodeRune(v)) }
}
```

The example returns 65536. `fullRune` accepts an already malformed
prefix because appending more bytes cannot repair it. A truncated but
otherwise legal prefix still needs input. Both `decodeRune` and
`decodeLastRune` consume one byte on error and return U+FFFD. Check
`Decoded_size` to distinguish an error (1), a literal U+FFFD (3) and
empty input (0). Decoding from the end examines at most four bytes.

`runeCount` counts malformed bytes individually. `validUtf8` rejects
them. Both require a valid view, as do the prefix and decoding operations.
`runeStart` tests the continuation tag and rejects integers outside
0–255. `validRune` and `runeLen` take signed integers and reject surrogates
and values outside 0–0x10FFFF. Invalid scalars have length −1.

Run the focused JS check with the packaged compiler from the repository root.

```sh
bash tests/library/check.sh "$WVL" --utf8
```

The [Go oracle](../tests/library/oracle/utf8.go) compares the eight byte
reader and scalar operations with Go's [unicode/utf8](https://pkg.go.dev/unicode/utf8).
Cases include all one-byte inputs, every possible second octet for nine
selected leads, truncated encodings, sentinels just outside the visible
window and long repeated sequences. The [six laws](../tests/library/encoding/utf8.lawspec)
also cover text round trips and scalar boundaries. The runner checks three
deliberate changes to error width, reverse alignment and incomplete-prefix
handling. The [JS smoke test](../tests/library/encoding/utf8.rs.wvl)
checks signed integers outside Go's byte and rune domains separately.
This evidence covers the JS profile. It excludes encoding, string-specific
overloads and other backends.

The [coverage table](roadmap/reference/library-coverage.tsv) records
`Utf8Bytes` separately from Go UTF-8 operations on text. Its focused run
has its own compiler digest in [library-run.json](roadmap/reference/library-run.json).
Only a newly registered module can be added to an existing baseline with
`python3 -B tools/parity/library.py --add-log FILE --wvl "$WVL"`. The
log must include the successful focus marker, positive Go comparison count
and passing JS program. A subsequent full [library run](roadmap/reference/README.md#library-execution-evidence)
replaces the combined record.

## HTTP and MIME header fields

[HttpHeaders](../stdlib/net/headers.rs.wvl) uses scalar Text and immutable
header tables. Import the module with [TextSearch](../stdlib/text/search.rs.wvl).
The operations below follow Go's [net/http](https://pkg.go.dev/net/http#Header)
and [net/textproto](https://pkg.go.dev/net/textproto#MIMEHeader).

| Operation | Behavior |
| --- | --- |
| `canonical(key)` | Uppercase an initial ASCII letter or a letter after a hyphen, lowercase other ASCII letters. Keep the whole input if any character falls outside the token alphabet. |
| `trimString(value)` | Drop only space, tab, CR and LF at either end. |
| `empty()`, `add(h,key,value)`, `set(h,key,value)`, `del(h,key)` | Return a fresh table. Add appends in order and set replaces every value for the canonical key. |
| `has(h,key)`, `count(h)`, `get(h,key)`, `all(h,key)` | Test membership, count distinct fields, read the first value or read the full vector. Use has to distinguish absence from an empty first value. |

The table stores invalid names and arbitrary values verbatim. A trusted
sender must still decide which fields can go on the wire and validate the
values. This subset excludes wire parsing, arbitrary non-UTF-8 strings,
serialization and mutation of earlier tables through aliases.

```sh
bash tests/library/check.sh "$WVL" --headers
```

The [Go comparison](../tests/library/oracle/headers.go) checks mixed-case
aliases, every ASCII character in a name, invalid keys, replacement,
deletion, repeated values, whitespace and a 12,288-character name. The
[six laws](../tests/library/net/headers.lawspec) include 512 trials each
for canonicalization and ordered insertion. Two deliberate changes to
capitalization and replacement must fail. The focused JS result counts
14,998 comparisons once across both reference mappings.

### Sending a typed header table

[HeaderReply](../stdlib/node/header_reply.rs.wvl) sends through the
[owned Node reply](resources.md#a-single-reply-per-request). This listener
accepts an empty table or one `Allow` field. For example, a handler can
append two methods under different spellings of the same field name.

```rs
fn reject(owner: ReplyOwner) -> Text needs { HttpReply }
{
    let h = add(set(empty(), "aLLow", "GET"), "ALLOW", "HEAD");
    sendHeaders(owner, 405, h, "{\"result\":false}")
}
```

The listener receives `Allow: GET, HEAD`. Empty values, extra fields and
oversized lists consume the owner by cancellation (503). The host also
refuses malformed or duplicate method tokens and discards the response
(500). The [live test](../tests/resources/reply/live.mjs) checks the
512-byte boundary, an injected line break, repeated names, deleted
fields and HEAD without a body. Arbitrary response header writing remains
outside this listener's authority.
