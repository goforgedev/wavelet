# Packaged targets

Use `wvl run --target TARGET` to compile and execute a program. Use `wvl build --target TARGET FILE -o OUTPUT` to save an artifact at a new path. The compiler runs on Node. Each target has its own runtime requirements.

From the matching source checkout, try these examples.

```sh
wvl run --target wasm examples/armboot/six.rs.wvl
wvl run --target jvm tests/targets/answer.rs.wvl
wvl run --target go --entry Answer.changed tests/targets/answer.rs.wvl
wvl run --target beam --entry Answer.broken tests/targets/answer.rs.wvl
```

Expect 42, 42, 12 and a nonzero exit. [Answer](../tests/targets/answer.rs.wvl) imports [DoubleValue](../tests/targets/twice.rs.wvl). The changed entry takes the other branch. The broken entry calls `twice(0)` and violates its precondition.

## Choosing a target

| Target | Runner used by `run` | Saved artifact and recommended name |
| --- | --- | --- |
| `js` | Node | CommonJS program `main.cjs` |
| `ts` | TypeScript compiler with ES2020 and Node | TypeScript source `main.ts` |
| `go` | Go compiler and the resulting executable | Go main package `main.go` |
| `beam` | `erlc` and `erl` | Erlang source `wavelet_program.erl` |
| `jvm` | `javac` and `java` | Java source `WaveletMain.java` |
| `clr` | .NET 10 SDK, offline project build, then `dotnet` | C# source `Program.cs` |
| `wasm` | Node WebAssembly engine | Binary module `demo.wasm` |
| `arm64-macos` | Apple Silicon macOS with `cc` | Mach-O executable `demo` |
| `x86_64-linux` | Linux x64 with `cc` or the Podman route below | ELF executable `demo` linked to the builder's libc |

Generating hosted source requires only the compiler. Wavelet emits native instructions and relocation records. The assembler inserts calls and `cc` compiles the runtime and links the executable. Wasm exports the qualified entry, for example `Answer.main` or `Flat.main`, with an i64 result. Console programs import `wavelet.print` taking one i64. A Wasm Bool result is 0 or 1. The runner suppresses the Unit result.

See [distribution and release checks](distribution.md) for platform commands, runtime assumptions and delivery options.

## Supported programs

All nine targets support signed 64-bit Int, Bool, Unit, Unicode Char values, checked arithmetic, bindings, direct calls, recursion, short-circuiting, conditionals, contracts and integer Console output. Supply a public entry or a flat main. For `run`, put [typed argument values](check.md#run-with-typed-arguments) after `--`. A standalone application `build` requires a nullary entry. Use explicit files to constrain sibling discovery. Every selected function must fit the target profile. The native emitter allows 64 parameters and 4,040 total frame slots per function. Stack limits vary by runtime.

The development compiler after beta.11 supports [opaque ResourceId
values](resources.md#fresh-identities) on all nine application targets.
Run `bash tests/resources/pool/identities.sh "$WVL"` to check them with
a rebuilt compiler. Checked helper signatures also carry `linear Int` and
`linear ResourceId` across modules and recursive calls. The compiler checks
each move before erasing the wrapper. Helpers can also take immutable
`borrow Int` and `borrow ResourceId` inputs. A borrowed view cannot
be returned, stored or captured. The underlying scalar can be copied
after reading. Entry points refuse borrowed and linear interfaces. The [transfer tests](../tests/resources/portable/README.md)
include positive traces and invalid builds.

All nine targets accept nested single-field records ending in an Int,
ResourceId or optional resource identity. The entire record can be a value, a linear owner or a borrowed
input. Nominal checking precedes erasure. Generated field updates evaluate
the receiver before the replacement, even when the receiver traps. The
tests check the order of observable effects on each backend. Multiple
fields, cyclic wrappers, general linear closures, maps and the full pool
remain outside this portable subset.

The [portable scope test](../tests/resources/portable/README.md) extracts
the pool's actual `Scope` and `sameScope` definitions. An enum with one
empty arm and one plain ResourceId payload can cross a checked helper
boundary. Match both constructors by name. To bind a key from a computed
subject, assign that subject to a local before matching. Wildcard payloads
accept computed subjects directly. The test verifies single evaluation,
nominal typing, borrow restrictions and rejection of forged identities.

The current source extends the beta.7 profile. **Every target** supports Char literals, scalar equality, function parameters, internal return values, `char_code` and checked `char_of`. **JS, TS, Go, BEAM, JVM and CLR** additionally support Text, the text operations below and printing Char as an entry result.

| Operation | Semantics |
| --- | --- |
| `text_len(s)` | Number of Unicode scalar values |
| `text_concat(a, b)` | Concatenation without normalization |
| `text_at(s, i)` | Char at zero-based scalar index `i` |
| `text_slice(s, i, j)` | Half-open scalar range with `0 ≤ i ≤ j ≤ text_len(s)` |
| `char_code(c)`, `char_of(n)` | Conversion between Char and its scalar number, excluding surrogates |
| `char_text(c)` | One-scalar Text |

A combining mark counts separately. An astral character such as 🐢 counts once. Invalid scalar numbers and out-of-range indices trap before narrowing to host indices. [Go's typed imports](go.md) also expose 67 functions in eight standard packages. Their own byte-index operations keep Go semantics.

```sh
wvl run --target ts tests/targets/text/runes.rs.wvl
wvl run --target jvm --entry Scalars.last tests/targets/text/scalars.rs.wvl
wvl run --target beam --entry Runes.greet tests/targets/text/runes.rs.wvl
```

These print 42, 🐢 and Ωé🐢 respectively. The original beta.7 binary rejects some of these examples. Rebuild from matching source before testing these extensions.

Wasm and native targets reject Text and direct Char entry results before writing output. Return `char_code(value)` as Int for these targets. The [scalar example](../tests/targets/char/points.rs.wvl) handles an astral character and both sides of the surrogate interval. Collections and much of the standard library still rely on the broader JS backend. The tests below establish the listed subset, with rich LawSpec projects and compiler self-hosting on other targets still open.

### Direct tail calls

When a function returns its own fully applied call, the packaged targets
can reuse the current frame. This includes both result arms of an `if`
and the right side of a short-circuit Boolean operation. The test, the
left operand and arguments are ordinary expressions. Arguments run once,
in order, before any parameter changes. Each iteration rechecks the
preconditions and evaluates local bindings again.

JS, TS, Go, the JVM and .NET use a loop. Wasm uses a structured loop with
a branch to its header. Native code jumps past the prologue and argument
saves after copying the evaluated expressions into parameter slots. BEAM
uses its own tail calls. No runtime stack setting is required.

Postconditions and JS stream cleanup need their original frame. These
paths, recursive calls inside pattern matches, partial applications,
mutual recursion and calls followed by more work have no bounded stack
guarantee here. A call under addition still returns to the addition.

Run [the tail checks](../tests/targets/tail.sh) with a rebuilt compiler.
The [program](../tests/targets/scalar/tail.rs.wvl) crosses the calling
convention's register boundary, rotates arguments 1,000,001 times and
tests a million short-circuit iterations. The ordered trace checks side
effects. Three negative entries check a later precondition, an earlier
frame's postcondition and checked overflow. Saved artifacts also run
independently. The [ownership test](../tests/targets/tail-owner.sh)
passes a linear resource identity one million times across recursive
calls, observes the same identity at the destination and rejects an
attempt to use the original owner again. Both scripts accept a list
of target names to limit the selection.

```sh
bash tests/targets/tail.sh "$(command -v wvl)" js wasm go
bash tests/targets/tail-owner.sh "$(command -v wvl)" js wasm go
```

The [native comparison](../tests/targets/policy/README.md) measures
direct slot reuse and register re-entry on the same workloads. Select
the experiment in the benchmark runner. The distributed CLI retains
direct slot reuse.

## Checking the compiler

Use a matching installed compiler or a [rebuilt compiler](release.md). If your seed is beta.12, use the [bootstrap script](../tools/convert/from-beta12.sh) to add the new compiler inputs and refresh the target help. For a current seed, replace the script invocation with `wvl rebuild -o "$out/wvl"`. Point the source build at this checkout's standard library and compare the second stage.

```sh
out=$(mktemp -d)
bash tools/convert/from-beta12.sh "$(command -v wvl)" "$out/wvl"
export WVL_STDLIB="$PWD/stdlib"
"$out/wvl" rebuild -o "$out/again"
cmp "$out/wvl" "$out/again"
"$out/wvl" targets check js wasm
bash tests/targets/adversarial.sh "$out/wvl" js wasm
bash tests/targets/artifacts.sh "$out/wvl" js wasm
```

Pass other target names after the compiler path. Omit all target names to test the full matrix. On non-Linux-x64 hosts, the Linux runner needs an explicitly selected local Linux amd64 Podman image with `cc`, assembler, linker and C headers. The runner disables networking and image pulls. Set the variable to your locally verified image, for example the following test image.

```sh
export WVL_AMD64_IMAGE=localhost/lawspec-native-toolchain:ghc-9.14.1-amd64
"$out/wvl" targets check
bash tests/targets/adversarial.sh "$out/wvl"
bash tests/targets/artifacts.sh "$out/wvl"
bash tests/targets/characters.sh "$out/wvl"
```

- `targets check` starts fresh compiler processes, disables the reference compiler, checks module and flat execution and runs a portable LawSpec campaign with seed 42 and 100 trials. Go adds two library checks.
- [Adversarial checks](../tests/targets/adversarial.sh) compare exact output, including six-argument evaluation order, signed division and remainder, the minimum Int, lazy branches, Bool and Unit. They require recognizable runtime failures for overflow, remainder by zero and a false postcondition. Hosted checks add Unicode output, escaped NUL, scalar boundaries and invalid indices. Unsupported profiles must reject text before creating output.
- [Binary Char checks](../tests/targets/characters.sh) cover literal decoding, Char calls, equality, the full scalar range, invalid conversions and rejection of direct Char entry output. With no target arguments this script tests Wasm and the two native platforms.
- [Artifact checks](../tests/targets/artifacts.sh) invoke `build`, verify refusal to overwrite, compile and run saved programs outside Wavelet, then compare output byte for byte.

The earlier beta.3 frame migration and historical checks remain available in `git show 90e020f:docs/targets.md`.

## Calling Wavelet from Erlang or Elixir

Use the build-only `beam-lib` profile to call one explicitly exported pure
function inside an existing OTP application.

```sh
wvl build --target beam-lib --entry Value.show \
  tests/targets/beam_library/value.rs.wvl -o wavelet_program.erl
erlc wavelet_program.erl
elixir -pa . -e 'IO.puts :wavelet_program.call("one", "🌊", true, 2)'
```

This prints `on🌊`. The output basename determines the module. For
example, `-o title.erl` exports `title:call/N`. Use a lowercase ASCII
letter followed by ASCII letters, digits, underscores or @ signs, up to
255 characters before the extension. Give independent calculations
distinct filenames. Each module exports one checked function. The
[LiveView fixture](../tests/live/phoenix/check.sh) loads three together.

Parameters and results are signed 64-bit
integers, booleans, UTF-8 binaries for Text or one-scalar UTF-8 binaries
for Char. A failed check raises in the calling process. Validate message
sizes and isolate work under a supervisor when handling remote data.
Private names, effects and ownership-bearing arguments are excluded from
the export surface. Use `beam` to build a command-line program.

Native calls on Apple Silicon and Linux x86-64 use the platform's integer
argument registers followed by aligned stack arguments. The wrapper still
expects a zero-argument entry. On AArch64 the scaled stack offset can
address 4,096 eight-byte words. The largest outgoing argument area
needs 56 words. Both native backends reserve at most 4,040 slots for
arguments and intermediate values, touching each 4 KiB of the frame
as the stack grows. The [map trace](../tests/targets/stamp_frame.rs.wvl)
crosses the earlier one-page boundary. See [argument tests](../tests/targets/stack.sh).

## Call a Wavelet calculation from Wasm

The build-only `wasm-lib` profile selects a public function with pure
effects, up to 255 arguments and one scalar result. The function name
is the only export. The module has no imports. Use Int, Bool and Char.
A source unit containing a Console call is rejected even when that call
is outside the selected entry. Keep unrelated effects in a separate unit.

```sh
wvl build --target wasm-lib --entry Symbols.choose \
    tests/targets/wasm_library/scalar.rs.wvl -o choose.wasm
```

Use the [scalar adapter](../tools/targets/scalar.mjs) from the checkout
or `@goforgedev/wavelet/source/tools/targets/scalar.mjs` in the matching
npm package. It checks the expected name and signature at instantiation,
then argument types, widths and arity before each call.

```js
import {calculation} from './tools/targets/scalar.mjs'
const bytes = await fetch('./choose.wasm').then(r => r.arrayBuffer())
const module = await WebAssembly.compile(bytes)
const choose = calculation(module, 'Symbols.choose', 'Char Bool Char Char')
console.log(choose(true, '𐌀', 'β'))
```

The custom section `wavelet.scalar.1` is UTF-8. It lists the result
first, then each parameter, separated by single spaces. At the Wasm
boundary every value is an i64. JavaScript uses a signed 64-bit bigint,
a boolean or a one-scalar string. Direct raw calls bypass host checks
and may wrap an integer before the module runs. The compiler emits
guards for invalid Boolean and Unicode scalar representations.

This adapter is for trusted compiler output. Metadata does not authenticate
a third-party module, guarantee termination or constrain resource use.
[Worker tests](../tests/targets/wasm_library/check.sh) instantiate the
calculation afresh in each worker. Only a checked integer from the
named source reaches the guest. The JS launcher remains trusted and
can use Node APIs. Do not send it untrusted host code.

## Build a calculation for the browser and BEAM

Use this when a browser can preview a public decision and an OTP service
must compute the authoritative result again.

```sh
wvl build --target live --entry Alternative.eligible \
  examples/live/{fit,alternative}.rs.wvl -o alternative
node tools/targets/verify-live.mjs alternative alternative/manifest.json
erlc -Werror -o alternative alternative/alternative.erl
```

Choose an unused output directory with a lowercase initial and a valid
Erlang module name. Wavelet takes one source snapshot, checks it once
and lowers the same procedures into two libraries. The compiler stages
the output beside its destination and renames it into place. It refuses
an existing file, link or directory. Use a single writer per destination.

* Serve only `public/`. Its Wasm module has the selected export and no
  imports. Its `scalar.mjs` checks the signature and call arguments.
* Load the compiled Erlang module in the service. Call
  `alternative:call/8`. Keep application secrets, private inputs and
  effects out of the source set given to this build.
* Save `manifest.json` with the trusted build record. Before deployment
  run the verifier on the transferred directory and that saved copy.
  The local example checks internal consistency. A hash supplied by
  the same untrusted sender as the files cannot verify provenance.

The three named library targets check the entire supplied input against
their profiles. For emission the compiler starts at the selected entry
and follows direct calls in instruction order. A shared helper or recursive
cycle appears once. The [closure check](../tests/targets/live/closure.sh)
changes source order, a helper name and unrelated bodies without changing
either artifact. Changing a reachable helper changes both. This is a byte
identity for the given compiler, export and ABI. The build does not detect
arbitrary equivalent calculations or eliminate data in dead branches.

To pin a browser preview to that service deployment, pass the service's
saved Wasm SHA-256 to the shared bridge. The bridge snapshots the supplied
bytes, checks their digest, and checks the export name and scalar signature
before returning the function. The digest must come from a trusted source.
Keep the application and the bridge itself in the trusted deployment.

```js
import {verifiedCalculation} from "./scalar.mjs"
const response = await fetch("./alternative.wasm")
if (!response.ok) throw Error("Preview unavailable")
const expected = document.querySelector('meta[name="preview-sha256"]').content
const eligible = await verifiedCalculation(
  new Uint8Array(await response.arrayBuffer()), expected,
  "Alternative.eligible", "Bool Int Int Int Int Int Int Int Int"
)
const fits = eligible(0n, 6n, 0n, 1n, 12n, 6n, 1n, 12n)
```

This requires Web Crypto, available in secure browser contexts. The
[LiveView adapter](../tests/live/phoenix/client.js) uses a request timeout
and keeps the service path available when loading or checking fails.

The common profile accepts pure first-order functions on Int, Bool and
Char. All included code must lower to the import-free Wasm profile.
This is ahead-of-time distribution. It does not serialize closures or
move live capabilities across machines. See the [LiveView integration](beta13/live.md)
and [cross-language checks](../tests/targets/live/check.sh).

For narrower host privileges, see the [process calculation pool](workers.md#run-a-pure-calculation-in-a-separate-process).
