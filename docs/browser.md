# Browser programming

Use `wvl page App files... -o out.html` for a complete document with a main element named `app`. Use `wvl app App files... -o out.mjs` to mount in an existing page. Both commands load the browser standard library. For a legacy page, they call the public `main() -> Bool` when the document is ready. Return true on success. A public `event(kind: Text, id: Text, x: Float64, y: Float64, value: Text) -> Bool` receives subscribed events. Returning true requests cancellation of the browser's default action.

## Keep one model per mount

[CounterApp](../examples/browser/mount.rs.wvl) is a small retained application. Import [Application](../stdlib/browser/application.rs.wvl). Define a private Model and a Transition containing `model: Model` and `commands: Commands`. Export these functions.

| Entry | Responsibility |
| --- | --- |
| `init(Environment) -> Transition` | Read the initial size, display scale and query, and build the model once |
| `update(Model, Event) -> Transition` | Share unchanged fields and return the next model and a command list |
| `view(Model) -> Html` or `render(Model) -> Bool` | Describe a UI tree or paint a canvas |
| Optional `inspect(Model) -> Text` | Report stable application state for replay tests |

The page entry mounts automatically. An app module exports `mount(root, options)`. Each mount owns a separate runtime and has `send(kind,id,x,y,value)`, `flush()`, `inspect()` and `dispose()`. With `manual` set, flush explicitly after a batch. With `headless` set, pass a null root, provide environment values in options and replay recorded completions. Headless replay requires a pure initializer and update. It skips drawing, timers and effect callbacks.

The driver installs each transition before interpreting its commands. Nested dispatch queues events. Drawing coalesces on the animation frame. A timer delivers a `timer` event and an effect callback reports `effect`. Reusing a timer ID replaces it. Disposal cancels timers, drops the model, disconnects subscriptions, releases resources and clears the root. Browser event details and cancellation are available during synchronous dispatch through [DOMEvents](../stdlib/browser/dom_events.rs.wvl).

## Open a local document and export work

[BrowserFiles](../stdlib/browser/files.rs.wvl) gives each mount eight named
request slots. Start one operation in a trusted DOM click or non-repeating
Enter or Space key handler. The browser must report active user activation.
A timer, startup, replayed event or scripted click cannot grant access.
A request can read only the file the user chooses in the system picker.

| Start operation | Result on success |
| --- | --- |
| `chooseText("open", 65536)` | `Loaded(name, text)` with strict UTF-8 |
| `saveText("save", "draft.txt", text)` | `Downloaded()` for a text Blob |
| `savePng("save", "picture.png", "canvasId")` | `Downloaded()` for a PNG |

Each call returns a `FileRequest`. Inspect `fileStatus(request)` immediately.
If the start was rejected, `Failed(reason)` reports `denied`, `invalid` or
`capacity`. No event follows a rejected start and the old slot is preserved.

A successful start replaces any previous request for that ID. Pending work
reports `Waiting()`. On a `file` event use `fileStatus(currentFile(id))`
to inspect the result. The event value carries a status string only.
Closing the picker without choosing a file reports `Cancelled()`. An empty
file is a successful read. The byte limit is inclusive, from 1 byte to 16 MiB.
Malformed UTF-8 fails with `utf8`. The decoder preserves a leading BOM.
Read errors report `read` or `denied`.

Use a nonempty ID of up to 128 UTF-16 units and a simple download name of
up to 255 units without path separators. A canvas must be in this mount.
PNG export allows up to 4,194,304 source pixels. A missing or zero-sized
canvas reports `canvas`, blocked access reports `denied` and a failed
encoder reports `encode`. All outputs are limited to 16 MiB. Excess size
reports `too-large`. `Downloaded()` means the adapter submitted the browser
download. The browser controls prompting and final storage on disk.

`cancelFile(request)` cancels a pending operation once. A native picker may
stay open, but its later result will be ignored. `releaseFile(request)`
retires the slot immediately. Replaced and retired handles report `Stale()`.
Object URLs expire after one second or earlier on release, replacement or
disposal. Disposal aborts in-flight readers and drops all slots. The runtime
enforces this boundary per mount. Application code in the same mount can
look up a shared ID and retain copies of text.

See the [working page](../tests/resources/files/files.rs.wvl). Run the
[checks](../tests/resources/files/check.sh) with a rebuilt compiler and
Playwright with Chromium and WebKit installed.

```sh
WVL_PLAYWRIGHT=/path/to/node_modules/playwright \
  bash tests/resources/files/check.sh /path/to/wvl
```

## Remember a reader's place

[BrowserStorage](../stdlib/browser/storage.rs.wvl) saves small preferences across reloads using the browser's local storage. A divider can accept values from 10 through 90 and open at 50 when nothing usable was saved.

```text
import BrowserStorage (
    readInt,
    writeInt,
    readText,
    writeText,
    removeItem
)

fn divider() -> Int
{
    readInt("reader.v1", "divider", 10, 90, 50)
}

fn savePosition(chapter: Text) -> Bool
{
    writeText("reader.v1", "chapter", chapter)
}
```

| Operation | Result |
| --- | --- |
| `readInt(scope, key, minimum, maximum, fallback)` | Signed 64-bit Int within inclusive bounds, or the supplied fallback |
| `readText(scope, key, fallback)` | Text, including an intentionally saved empty string, or the supplied fallback |
| `writeInt(scope, key, value)` | True when the integer was stored |
| `writeText(scope, key, value)` | True when the text was stored, up to 16,384 UTF-16 code units |
| `removeItem(scope, key)` | True when the key was removed or already absent |

Choose a stable scope per application and schema version. Use 1 to 128 ASCII letters, digits, dots, underscores or hyphens for each scope and key. The provider reserves `wavelet:v1:<scope>:<key>` and tags integers and text separately. It never clears the whole store. Same-origin mounts using the same scope share data. Scopes prevent accidental collisions. Other scripts on the origin can still read and change the data, so keep secrets elsewhere.

Missing keys, invalid encodings, type mismatches, reversed bounds and denied access return the supplied fallback unchanged. Invalid keys, blocked writes and exhausted quota return false. Keep the current model usable when saving fails. Read once on startup and save when a gesture finishes or a reading position settles. In a retained application, perform writes in an effect callback to keep update and replay deterministic.

Run the [storage checks](../tests/browser/storage.rs.wvl) in a fresh browser profile.

```sh
out=$(mktemp -d)
wvl page StorageChecks tests/browser/storage.rs.wvl -o "$out/storage.html"
wvl test-page "$out/storage.html" --expect "Storage passed"
wvl preview "$out/storage.html" --query phase=save
```

Open the preview URL. The page saves two values and updates the URL to `phase=load`. Reload once to check both values and remove them. Expect `Storage passed load`. With site storage blocked, open `?phase=denied` and expect `Storage passed denied`. Keep the same scheme, host and port throughout. The `malformed` and `quota` phases are for disposable profiles with corrupted records or a prefilled store.

## Load and draw

[Assets](../stdlib/browser/assets.rs.wvl) gives each request a slot and generation. Replacing a slot retires its previous generation. Read `current(id)` when an asset event arrives and check readiness before accessing the result. Policy bounds bytes, timeout, retries, cache lifetime and decoded pixels. The pixel limit is checked after image decode. Release the request when finished. `rgba` returns a separate row-major snapshot through a temporary canvas. Browser color conversion applies.

To bundle a local file, pass `--embed /preview.webp=FILE` to `page` or `app` and request the exact path through Assets. The generated module contains the bytes. Linked reads respect the same limits and need no network. This option does not rewrite arbitrary DOM URLs.

[Packed](../stdlib/browser/packed.rs.wvl) offers a checked writer, immutable publication, slices and numeric transforms. GPU conversion returns independent arrays. Zero-copy worker ownership transfer remains open. [DOMPage](../stdlib/browser/dom_page.rs.wvl) handles history, focus, modal dialogs and keyed children. [CanvasPaths](../stdlib/browser/dom_paths.rs.wvl) supplies retained geometry, fill rules, hit tests, dashes and pixel access. [GLTextures](../stdlib/browser/gl_textures.rs.wvl) covers single-channel and depth targets. Subscribe to loss and restore, cancel loss while handling it, and rebuild invalidated GPU objects on restoration.

## Choose a layer

| API | Use | Working example |
| --- | --- | --- |
| [UI](../stdlib/browser/ui.rs.wvl) | Describe elements, styles and listeners as typed trees. Replace a subtree and restore focus. | [Counter](../examples/browser/counter.rs.wvl) |
| [DOM](../stdlib/browser/dom.rs.wvl) | Element handles, local pointer coordinates, window events, frames, focus, subscriptions and scaled Canvas 2D drawing | [DOM and Canvas checks](../tests/browser/dom.rs.wvl) |
| [Browser](../stdlib/browser/browser.rs.wvl) | Floating point, math, bytes and typed buffers | [Packed buffer checks](../tests/browser/packed.rs.wvl) |
| [WebGL2](../stdlib/browser/gl.rs.wvl) | Contexts, programs, vertex and index buffers, textures, uniforms, instancing, pixel reads and resource disposal | [Triangle](../examples/browser/triangle.rs.wvl) |
| [RasterDSL](../stdlib/browser/glsl.rs.wvl) and [ShaderInputs](../stdlib/browser/gl_inputs.rs.wvl) | Build shader expressions and attributes in Wavelet | [Texture checks](../tests/browser/gl_textures.rs.wvl) |

WebGL2 is the current browser graphics profile. Desktop OpenGL and a matching Wasm host API remain open. Applications should handle an unavailable context, release resources when done and recreate them after context loss. Use DOMPage.reconcile for keyed children and UI.replace for whole subtrees.

## Package interoperation

Wavelet turns a `foreign` signature into a typed function at its declaration site. Import the function by name, as you would any other Wavelet function. The `page` and `app` builds follow reachable calls and install the required adapters automatically. Each mount gets one instance of each built-in package. Modules that declare different functions of the same package can exchange handles. Unused WebGL methods are omitted. A `web` library keeps its full declared interface.

The [shared device check](../tests/browser/bindings/check.rs.wvl) opens a WebGL device through one declaration and closes it through another. Run it from the source root.

```sh
out=$(mktemp -d)
wvl page SharedDevice tests/browser/bindings/*.rs.wvl -o "$out/device.html"
wvl test-page "$out/device.html" --expect "Shared device passed"
```

The browser compiler resolves the built-in packages `wavelet:dom`, `wavelet:files`, `wavelet:storage`, `wavelet:webgl2`, `wavelet:packed` and `wavelet:assets`. A Wavelet [foreign declaration](../examples/packages/path.rs.wvl) can also describe a synchronous ES module. Compile the [label example](../examples/packages/label.rs.wvl) against the Node path library.

```sh
out=$(mktemp -d)
wvl web Labels examples/packages/*.wvl -o "$out/labels.mjs"
```

Use `web` for a library. It emits ES exports without calling main. Bare package names require the host's resolver or a bundler. The page command packages its module as a data URL, so use a separate module for relative imports. External package code runs with the host's authority. Only import trusted libraries. Int uses BigInt. Float64 uses number. F64Buffer uses Float64Array, and U8Buffer and Bytes use Uint8Array. Results are checked at the boundary.

## Use a Wavelet scalar calculation in a page

A page can call the same public calculation that the service runs on the
BEAM. The UI owns browser events, DOM nodes, pixels and device lifetimes.
The calculation receives only Int, Bool and Char values. Write its
declaration once using the original module and function names.

```text
foreign Fastener "catalog-filter"
{
    fn fits(Int, Int, Int, Int, Int, Int) -> Bool
}
```

Build from this checkout using the matching compiler. Install esbuild
locally or set WVL_ESBUILD to the esbuild executable. The test uses
0.28.2.

```sh
out=$(mktemp -d)
wvl build --target live --entry Fastener.fits examples/live/fit.rs.wvl \
    -o "$out/preview"
wvl build --target wasm-lib --entry Symbols.choose \
    tests/targets/wasm_library/scalar.rs.wvl -o "$out/mark.wasm"
wvl page CatalogDisplay tests/browser/wasm/*.rs.wvl \
    --dependency "catalog-filter=$out/preview/public/preview.wasm" \
    --dependency "catalog-mark=$out/mark.wasm" -o "$out/catalog.html"
wvl test-page "$out/catalog.html" --offline --expect '✓ 1 match'
wvl test-page "$out/catalog.html" --offline --click 35,18 --expect '🚫 0 matches'
```

The [page](../tests/browser/wasm/display.rs.wvl) calls `fits` on the
current filter and `choose` for a Unicode status symbol. Its canvas color
and the [WebGL check](../tests/browser/wasm/gpu/probe.rs.wvl) both depend
on the result. There is no per-application JavaScript adapter.

The bundler reads a trusted local Wavelet .wasm file. It checks for a
single import-free function, the expected qualified name and an exact
match between the scalar metadata and the parsed declaration. The
generated ES module embeds the bytes, instantiates them in the browser
and checks arguments and results with the shared scalar adapter.
Deployment requires permission to run WebAssembly. Treat generated
modules as code, since metadata checks alone cannot authenticate them.
Use the [live manifest](targets.md#build-a-calculation-for-the-browser-and-beam)
to compare deployed artifacts against a trusted build.

This is a synchronous call on the UI thread. Keep slow calculations in
a worker or on the service. The browser shell and DOM adapters still
run as JavaScript. Private data and capabilities stay outside Wasm.

## Read a JSON table

Use `fetchText` with an array of JSON arrays. The first call to `rowCount(request)` parses the complete response and caches the rows for that request generation. It returns -1 for stale, pending, non-text or malformed tables and 0 for an empty table. `cellText(request, row, column, fallback)` and `cellInt(request, row, column, fallback)` use zero-based coordinates and return the fallback for absent or incorrectly typed cells. Integers must be safe integers after JSON decoding. Use strings for exact larger values.

`findRow(request, first, limit, term)` searches string cells in the half-open interval. Both sides use JavaScript Unicode lowercase conversion. A blank trimmed query, invalid range or miss returns -1. Each lookup starts at first, so pass the previous match plus one for subsequent results. For larger or nested data, use the streaming reader and its bounded input views.

### Same-origin navigation

Use `DOMPage.pushAddress(address)` to create a browser history entry or `replaceAddress(address)` to update the current entry. Relative addresses resolve against the current document. Both operations return false for cross-origin URLs, URLs with credentials, unsupported protocols and browser failures. They do not load a document or trigger a popstate event. Use `DOMEvents.onNavigation` to observe Back and Forward. `pathPart(0)` reads the first decoded path component. Missing and malformed parts return empty text. `searchString()` preserves the encoded query and includes its leading question mark when present. A web server for path-based routes needs a fallback to the application page on direct loads.

## Navigation and local assets

DOMPage exposes pathPart(index) for a decoded, zero-based path segment, searchString() for the query including its leading question mark, and pushAddress(path) and replaceAddress(path) for browser history. The history operations reject external origins and credentials. Subscribe with DOMEvents.onNavigation and restore the application state on popstate. The web server must serve the page entry point on deep links.

Use scrollTop(element) and setScrollTop(element, pixels) to preserve pane positions. The browser clamps values to the scrollable range. linkStyle(path) and linkIcon(path) attach same-origin stylesheet and icon links once per resolved URL and kind. True indicates that the link was accepted. It does not guarantee the resource loaded.

## Checked JavaScript exports

Use `--checked` at the boundary between a JavaScript caller and Wavelet
modules. Build the [catalog and cart](../examples/browser/checked/) in one
artifact so they can exchange typed values.

```sh
wvl web bundle --checked examples/browser/checked/*.wvl -o shop.mjs
node --input-type=module <<'JS'
import { Catalog, Cart } from './shop.mjs'
const part = Catalog.Part(21n, true)
const line = Cart.Line(part, 2n)
console.log(Cart.quote(line))           // 42n
console.log(Cart.Line.signature.args)   // ['Catalog.Part', 'Int']
console.log(Cart.Line_part(line) === part) // true
JS
```

The compiler derives the expected types from the declarations. The
wrapper checks arity and every argument before calling the function. It
checks the result on return. Int uses signed 64-bit BigInt, Bool uses a
boolean, Text uses a well-formed string and Char uses one Unicode scalar.
Unit uses null. Checked exports reject unsupported signatures during
generation. The ordinary `web` command keeps its existing representation.

Public records and variants use opaque, frozen handles. Pass them to
exported constructors, functions, getters and immutable update functions.
A private weak map associates the handle with the underlying Wavelet
value and its declaring module and type. Another import of the same
artifact URL shares those handles. A separate instance or worker has its
own table. A copied signature, object or array cannot recreate a handle.
Use the checked module's `$wavelet` methods to send data to a different
worker or process. Both peers choose the expected type locally.

```js
import { $wavelet } from './shop.mjs'
const schema = $wavelet.describe('Cart.Line')
const text = $wavelet.encode('Cart.Line', line)
// In the other process using its own checked module
const received = $wavelet.decode('Cart.Line', text)
console.log(Cart.quote(received))
```

The frozen descriptor includes the version, qualified root and reachable
layouts in declaration order. Decoding checks the complete descriptor,
field count, enum tags, collection entries, Unicode and signed integers.
Integers use canonical decimal strings. Duplicate keys and nesting beyond
128 levels fail. The receiving instance allocates fresh handles. Aliases
and object identity do not survive a transfer. This API reflects supported
public data only. A peer can construct any valid data, just as a local
caller can. Check message size, authority and application invariants at
the transport boundary. Never use a serialized record as proof of access.

A public `Vec`, `Map` or `Set` declaration also exposes its checked
operations. Use the constructors to create an empty collection and
retain the new handle returned by each update.

```js
const part = Catalog.Part(21n, true)
const parts = Catalog.Parts_push(Catalog.Parts_empty(), part)
const index = Catalog.ByCode_put(Catalog.ByCode_empty(), 21n, part)
const saved = Catalog.Saved_insert(Catalog.Saved_empty(), 21n)
Cart.quote(Cart.fromParts(parts, 2n)) // 42n
Cart.pinned(index, saved, 21n)        // true
Catalog.ByCode_get(index, 21n) === part // true
```

A JavaScript array, Map or Set cannot stand in for the handle. The
boundary checks the key, value and collection types before dispatch.
Two separately declared vectors remain distinct even if their elements
have the same layout. Export the collection name and all element types
needed by its operations. A hidden element type fails generation.

This profile checks values at a JavaScript API boundary. It assumes
trusted generated code and host dependencies in the same realm. It
provides no isolation from code that can modify the JavaScript runtime.
Keep contended resources and privileged effects behind their own grants.
Run [the regression](../tests/browser/checked/check.sh) with an absolute
compiler path to check all seven views and the unchanged ordinary API.
