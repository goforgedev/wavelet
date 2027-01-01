# Foreign functions and browser dependencies

A Wavelet module imports named functions from a typed `foreign` declaration. The compiler lowers those signatures into function nodes before checking callers. The linker selects providers, the target emits its bindings, and a host resolves the artifact. No application callback builds source text. To start with beta.12, use the [bootstrap script](format.md#bootstrap-from-the-previous-npm-release).

## A JS or TypeScript dependency in a page or file

Use the checked-in [declaration](../tests/packages/provider.rs.wvl) and the same package key in a [page](../tests/packages/display.rs.wvl) and [module](../tests/packages/library.rs.wvl).

```text
foreign Geography "atlas-geometry"
{
    fn describe(Text) -> Text
}
```

From the source root, use a temporary directory for the dependency and the outputs. Substitute an existing package or a different local implementation at build time.

```sh
out=$(mktemp -d)
npm install --prefix "$out" esbuild@0.28.2
export WVL_ESBUILD="$out/node_modules/.bin/esbuild"
printf '%s\n' 'export const title = name => "Map · " + name' > "$out/caption.js"
printf '%s\n' "import { title } from './caption.js'" \
  'export function describe(name: string): string {return title(name) + " · ready"}' > "$out/describe.ts"
dep=atlas-geometry="$out/describe.ts"
wvl project tests/packages labels --dependency "$dep" --source-map
wvl page LayerDisplay tests/packages/provider.rs.wvl tests/packages/display.rs.wvl \
  --dependency "$dep" -o "$out/page.html"
wvl test-page "$out/page.html" --expect 'Map · Topology · ready'
wvl web LayerLabels tests/packages/provider.rs.wvl tests/packages/library.rs.wvl \
  --dependency "$dep" -o "$out/labels.mjs"
node --input-type=module -e "import {label} from '$out/labels.mjs'; console.log(label('Topology'))"
```

`--bundle` resolves installed packages from the working directory. Each `--dependency NAME=FILE` implies bundling and maps a package name to one source file. Pass it again for other names. Wavelet invokes the local `node_modules/.bin/esbuild` or `WVL_ESBUILD` with explicit arguments. [esbuild aliases](https://esbuild.github.io/api/#alias) handle package replacement and transitive imports. The resulting ES2022 module can be imported directly or embedded by the page target. Missing files, duplicate names and unresolved imports fail the build. Missing exports and invalid return values can fail at runtime. [TypeScript transpilation](https://esbuild.github.io/content-types/#typescript) strips types. Run the dependency's own type checker separately. Packages needing CSS loaders, separate asset outputs or Node services need their own integration.

The standard library exposes [UI nodes](../stdlib/browser/ui.rs.wvl) and typed DOM, Canvas, WebGL and resource operations. [WebImports](../compiler/browser/foreign.rs.wvl) builds a typed import plan. [BrowserRuntime](../compiler/browser/runtime.rs.wvl) generates host adapters. [WebExports](../compiler/browser/exports.rs.wvl) owns page packaging. The final targets still use JavaScript and, for a page, an HTML shell. The [Wasm bridge](browser.md#use-a-wavelet-scalar-calculation-in-a-page) accepts import-free scalar calculations. A fully structured target emitter remains open. Use `wvl app` for a mountable module in a host page. Leave off bundling for externally resolved ES modules.

## Node-hosted libraries

Use `wvl web` to produce a Node ES module. Omit browser bundling. Only load trusted code. Native signatures must match the actual ABI exactly. A mismatch can crash the process or corrupt memory. Importing a generated module initializes its foreign providers with the host process's authority. Compiling it does not load them.

| Specifier | Host and contract |
| --- | --- |
| `native:./libcalc.dylib` | [Node FFI](https://nodejs.org/api/ffi.html) with `--experimental-ffi`. Int maps to signed i64, Float64 to double, Bool to C bool. Export C symbols, including Rust cdylib functions with a stable C ABI. No pointer, text, struct, variadic or callback support. |
| `jvm:java.lang.Math` or `jvm:./Numbers.jar:demo.Numbers` | [java-bridge](https://github.com/MarkusJx/node-java-bridge) 2.8.1 with JDK 25. Static methods, including Kotlin static exports and Clojure gen-class methods. Int uses long. Supply supporting JARs via WVL_JVM_CLASSPATH using the host path delimiter before the JVM starts. |
| `clr:./Numbers.dll:Demo.Numbers` | [Node API for .NET](https://github.com/microsoft/node-api-dotnet) 0.9.47 with .NET 10. Public static methods, including F# module functions. Set DOTNET_ROOT to the runtime root and distribute dependencies such as FSharp.Core.dll. Int is restricted to the exact JS safe integer range. Avoid ambiguous overloads. |
| `exec:./double` | Runs a trusted executable directly with the member name followed by one string per scalar argument. Returns one UTF-8 result, stripping one trailing line ending. Integers use signed decimal, booleans use true and false. A nonzero exit, malformed numeric response, 30-second timeout or 1 MiB limit fails the call. |

Paths are relative to the emitted module. The managed and process bridges also accept Text. Use synchronous, named operations. The compiler does not infer a foreign ABI from an arbitrary file. A managed DLL and a native Windows DLL require different providers. The native test used macOS dylibs. Windows DLL and Linux shared object loading have not been qualified. A Wavelet Logo view uses the language frontend. A separate Logo interpreter would require an explicit callable interface such as the executable protocol.

To test a Java call from the source root, place the bridge beside the output.

```sh
out=$(mktemp -d)
npm install --prefix "$out" java-bridge@2.8.1
wvl web PlatformChecks tests/packages/runtime.rs.wvl tests/packages/platform.rs.wvl -o "$out/system.mjs"
node --input-type=module -e "import {answer} from '$out/system.mjs'; console.log(answer())"
```

The result is `42n`. This is a call from a Node module. The JVM backend has its own [language profile](targets.md). The development checks also used compiled C and Rust libraries, Java, Kotlin and Clojure JARs, C# and F# assemblies and a Go executable, each doubling 21. They exercise scalar interoperability on macOS arm64. Automatic arbitrary source ingestion, typed object lifetimes and loading the same providers from every backend remain open.
