# Run a local JSON service

Use Node 26 and the Wavelet CLI. The [Wavelet service](../tests/node/service.rs.wvl) owns routing, SQL, query arguments and the response. The [Node host](../stdlib/node/host.rs.wvl) owns local I/O. The commands below ran with Node 26.8.1 and the npm Wavelet 0.25.0-beta.5 compiler. Use the library sources in this checkout.

For browser startup on a local site, see [LocalBrowser](browser-launch.md).
It has its own host adapter and requires explicit permission.

## Build and run

From the Wavelet root, create an output directory and emit the two ES modules. The three typed declarations import `wavelet-node/host.mjs`. Keep that path under the output directory so Node resolves the same module for the launcher and the service.

```sh
set -eu
out=$(mktemp -d)
export WVL_REFERENCE="$out/missing"
mkdir -p "$out/node_modules/wavelet-node"
host="$out/node_modules/wavelet-node/host.mjs"
wvl run stdlib/node/host.rs.wvl > "$host"
wvl web NodeChecks stdlib/node/http_host.rs.wvl stdlib/node/file_host.rs.wvl \
    stdlib/node/sql_host.rs.wvl tests/node/service.rs.wvl -o "$out/service.mjs"
node "$host" "$out/service.mjs" --request GET /health
```

Expect `{"ok":true}`. Generate the small test inputs with the SQLite CLI and run a single request.

```sh
sqlite3 "$out/demo.sqlite" "CREATE TABLE items(name TEXT); INSERT INTO items VALUES ('A B+文'), ('another');"
printf 'Reader 🐢' > "$out/title"
route='/read/%F0%9F%90%A2?key=A+B%2B%E6%96%87&empty='
node "$host" "$out/service.mjs" --db demo="$out/demo.sqlite" \
  --resource title="$out/title" --request GET "$route"
```

Expect `{"checked":true}`. The test checks Unicode, a literal plus sign, an empty query value, exact signed integers, SQL NULL, missing rows and handle release. It requires attempts to write, attach a database, disable read-only mode or stack SQL statements to fail. The two original rows must remain in the database.

To exercise the same request over HTTP, run the following command. Port 0 selects a free loopback port. Use the printed address with `curl` in another terminal, including the path above. Expect HTTP 201 for the test, 404 for `/missing` and 200 for `/health`. A malformed path such as `/%XX` returns 400. Stop the listener with Ctrl-C.

```sh
node "$host" "$out/service.mjs" --db demo="$out/demo.sqlite" \
  --resource title="$out/title" --port 0
```

The host can also read Zstandard files. The optional `zstd` CLI here only creates the test data. The host uses Node's built-in decoder.

```sh
zstd -q -c "$out/demo.sqlite" > "$out/demo.sqlite.zst"
zstd -q -c "$out/title" > "$out/title.zst"
node "$host" "$out/service.mjs" --db demo="$out/demo.sqlite.zst" \
  --resource title="$out/title.zst" --request GET "$route"
```

## Scoped SQL results

Use [SqlRows.withRows](../stdlib/node/rows.rs.wvl) when a query can be
consumed in one callback. Pass the statement, two parameters, a reader of
type `fn(RowView) -> Text` and a fallback string. Use `size` and `value` on
the view. The callback cannot return or store its borrowed view. A failed
query returns the fallback. The raw API below remains available for
lower-level integrations. See [the nested query test](../tests/resources/sql.rs.wvl).

In a compiler built after beta.13, use `withOwner` to choose between
reading a result and dropping it unread. Its callback takes a one-use
`RowOwner` and needs `State`. Every normal path must transfer the owner
or consume it once. `finishRows(owner, read, fallback)` calls the reader
with a scoped `RowView` and releases the result. `discardRows(owner)`
releases it without reading. A failed query returns the supplied fallback.
A callback trap ends the request and the host clears the result table.

The [live SQLite test](../tests/resources/rows/service.rs.wvl) exercises
both branches, reaches the limit of 64 outstanding results, frees them,
and verifies recovery on the next request. The
[negative tests](../tests/resources/rows/check.sh) remove each release
and require the live probe to fail. The compiler rejects duplicate use,
a dropped owner, inconsistent branches and escaped borrows. A caller of
the raw integer API must still release its results explicitly.

## Write a service

Export `serve(method: Text, path: Text, query: Text) -> Text` from the module selected by `wvl web`. Return JSON text. The path is decoded once. The query is the original search string, including its leading question mark when present. HTTP status defaults to 200 on each request. An invalid JSON response or a thrown handler error returns a generic 500. The one-shot CLI prints the response body and exits unsuccessfully on HTTP errors.

| Typed import | Behavior |
| --- | --- |
| [HttpHost](../stdlib/node/http_host.rs.wvl) `queryValue(query, key)` | First URL-decoded value or empty text. A plus denotes a space. Use `%2B` for a literal plus. |
| `hasQuery(query, key)` | Distinguishes an absent parameter from an empty one. |
| `acceptHeader(fallback)` | The current [Node Accept value](https://nodejs.org/api/http.html#messageheaders), including explicit empty text. Missing fields, one-shot calls and calls outside synchronous dispatch return the fallback. During dispatch this also marks the response to send `Vary: Accept`. |
| `rawPath()` | Returns the original request target before the first `?`, including escaped separators and dot segments. Outside dispatch this returns empty text. The ordinary path argument remains decoded. |
| `replyAllow(methods)` | Sets the HTTP Allow header for this request. Accepts distinct uppercase ASCII methods separated by comma and space. Each must begin with a letter and contain up to 32 letters, digits or hyphens. Limit 512 bytes in total. Failure returns false and leaves the previous value intact. |
| `replyStatus(code)` | Sets a status from 200 through 599 for this request and returns success. |
| [FileHost](../stdlib/node/file_host.rs.wvl) `resource(name)` | UTF-8 text loaded at startup. An undeclared name returns empty text. |
| [SqlHost](../stdlib/node/sql_host.rs.wvl) `selectRows(sql, first, second)` | Runs one read-only statement with optional `?1` and `?2` text parameters. Returns a positive request-local handle, or 0 on failure. |
| `rowCount(handle)` | Row count, including 0 for an empty result. An invalid handle gives −1. |
| `cell(handle, row, column)` | Zero-based text value. NULL, missing cells and invalid handles give empty text. Integers preserve their full decimal value. Binary cells must decode as UTF-8. |
| `releaseRows(handle)` | Releases a live result. Returns false on an invalid or repeated release. The host drops all remaining results after each response. |

Use fixed SQL in Wavelet and bind user values. For example, `selectRows("SELECT name FROM demo.items WHERE name=?1", key, "")` queries the `demo` section. Additional `--db name=FILE` options support joins across sections. A result of 0 indicates an error even when zero rows would be a valid answer.

## Operating limits

- Bindings use named startup files. A request cannot choose a filesystem path. Section names are ASCII identifiers up to 63 characters, excluding `main` and `temp`. Resource names allow ASCII letters, digits, dots, underscores and hyphens up to 128 characters.
- Supply immutable, checkpointed SQLite snapshots. The host opens each attachment with `mode=ro&immutable=1`, enables query-only mode and restricts SQL operations through the SQLite authorizer. Do not point it at live databases or snapshots with pending WAL changes.
- Up to ten databases and 64 UTF-8 resources are allowed. The combined decoded resource limit is 64 MiB. Files ending in `.zst` or `.zstd` are decoded at startup. Each compressed database expands into a private temporary directory with a 2 GiB per-file limit. Normal shutdown removes these files. A forced kill can leave them behind.
- One request may hold 64 live results and an estimated 32 MiB of row data. Each statement is limited to 65,536 UTF-16 code units and 50,000 rows. These are materialization limits. They do not bound SQLite execution time or intermediate allocations. Use trusted service code, indexed queries and explicit limits.
- This is a synchronous loopback service at `127.0.0.1`, default port 8000. Local clients can reach it. The interface has no authentication, TLS, request-body API or streaming response support. Handle methods explicitly. Head requests suppress the response body.

## Route checks in the development build

Run `bash tests/node/check.sh /path/to/wvl`. The loopback test checks the
raw spelling of encoded separators and dot segments, an actual 405 with
`Allow`, a bodyless HEAD and header isolation after errors. The one-shot
CLI still writes only the JSON body. Services must validate the raw path
before using it to choose a route or interpret a parameter.

## Offer JSON on request

[NegotiatedCatalog](../examples/service/negotiated.rs.wvl) opts into
`acceptHeader("*/*")` before reading its SQLite catalog. An absent header
accepts the default representation. The
[media policy](beta13/library.md#mime-media-types) rejects malformed or
oversized lists with 400. Empty preferences, exclusions and incompatible
formats return 406. These errors use the same JSON problem shape.
[CatalogService](../examples/service/catalog.rs.wvl) retains its original
behavior and does not inspect Accept.

Only the Accept field is exposed. Repeated values arrive joined with
a comma and space. Access ends when the synchronous service returns
or throws. A handler that reads the field adds `Vary: Accept` to its
response, including HEAD and errors. Reading a field grants no access
to cookies, authorization or an arbitrary header map. Treat its content
as untrusted text.

From the checkout root, run the [loopback checks](../tests/library/database/pages/check.sh)
with Node 26, the SQLite module and a local Go toolchain.

```sh
WVL_LIBRARY_HTTP=1 bash tests/library/database/pages/check.sh /absolute/path/to/wvl
```

See [local sites](local-sites.md) for typed asset responses and streams.
