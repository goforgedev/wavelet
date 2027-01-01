# Wavelet

**Compiled for Correctness**

[Wavelet](https://www.npmjs.com/package/@goforgedev/wavelet) and
[LawSpec](https://www.npmjs.com/package/@goforgedev/lawspec) ship from
[goforgedev/wavelet](https://github.com/goforgedev/wavelet). LawSpec is the
first application written in Wavelet. Its reader, checker and generators live
in [the standard library](stdlib/lawspec). The original standalone project
serves as a reference. [Browse Python-style specifications](examples/lawspec/views/py).

Wavelet is a correctness-oriented programming language for high-assurance
software development. It lets you declare which effects a function needs,
check how it uses a resource and write executable laws for its behavior.

| Classification | Wavelet |
| --- | --- |
| Academic classification (design goal) | Resource-sensitive dependently typed programming language with refinement types and capability-based effects. |
| Market category | Correctness-oriented programming language. |
| Enterprise category | High-assurance software development. |

The **0.25.0-beta.14** compiler runs structured programs, builds browser
pages and checks specifications with LawSpec. It supports seven syntax
views. Files ending in `.rs.wvl` use Wavelet’s Rust-like syntax.

After beta.14, the development compiler adds plain `.wvl` and Java-style
`.java.wvl` and `.java.lawspec`. [Run paired programs and specifications
in all nine views](docs/dialects.md).

For example, the compiler rejects reuse of a reader after a helper transfers
it to a new binding. General dependent types, static refinements and
cancellation-safe handling of shared resources remain in development.
See [what the compiler checks today](docs/guarantees.md) for the passing
tests, proof boundaries and open work.

The [acceptance tests](docs/conformance.md) specify the language and standard
library behavior checked by this tree. See [writing laws in Wavelet](docs/lawspec.md#write-laws-in-any-wavelet-view)
and [distributing programs](docs/distribution.md).

Beta.14 adds [scalar inference across modules](docs/inference.md),
[proofs over two signed intervals](docs/finite-proofs.md#two-independent-signed-intervals)
and [reviewed local infrastructure changes](docs/infrastructure.md#review-a-local-change).
Programs using `WorkerData.read` must now declare the
[`TaskData` effect](docs/workers.md), including indirect callers.
See the [frontier assessment](docs/roadmap/three-levels.md) for test
coverage and remaining work.

## Infrastructure without an app

The [beta.14 CLI](docs/infrastructure.md) starts local messaging
with `wvl up --local` from [examples/cloud](examples/cloud). Any HTTP
client can use it. Export OpenTofu JSON with
`wvl up --env aws --emit out-aws`, substituting `gcp` or `azure` for
the other providers. Live cloud rollout and compute remain
[1.0 requirements](docs/roadmap/README.md#production-requirements-for-10).

## LawSpec and Wavelet

See the [beta.13 development record](docs/roadmap/beta13.md) for
[examples in Python syntax](examples/lawspec/views/py/),
[calculation placement with Phoenix LiveView](docs/beta13/live.md)
and [proof coverage](docs/beta13/proof.md). The
[feature review](docs/roadmap/reference/features.md) groups ten
source projects by behavior and lists remaining acceptance tests.

Use [Hegel](docs/hegel.md) for property testing. Run `lawspec hegel FILE -o DIR` to
generate a project, then run `npm install --ignore-scripts` and `npm test`
inside it. For direct execution, install `@hegeldev/hegel@0.6.11` locally
and run `lawspec hegel FILE`. Choose `lawspec test FILE --engine standalone` for bounded sampling.
See [recursive conversion](docs/lawspec-convert.md) and the
[dependency graph](docs/roadmap/README.md).

This release includes [standalone LawSpec project checks](docs/lawspec.md#run-the-compiler-as-a-project), [typed property targets](docs/projects.md#run-a-property), [nine execution profiles](docs/targets.md), and [foreign calls and browser dependency bundling](docs/interop.md). Start with the [bootstrap from beta.12](docs/format.md#bootstrap-from-the-previous-npm-release). Read the [library coverage review](docs/library.md) for the Go baseline, evidence limits and remaining gaps. [Both published packages passed a clean installation](docs/roadmap/beta14.md). Install both GoForge packages together to use the matching standalone LawSpec command. The older unscoped lawspec package uses a separate CLI.

```sh
npm install --save-dev @goforgedev/wavelet@0.25.0-beta.14 @goforgedev/lawspec@0.25.0-beta.14
npx lawspec project --list
npx lawspec project rules
```

## Run your first program

Use Node 26 and npm. The [public beta](https://github.com/goforgedev/wavelet/releases/tag/v0.25.0-beta.14) was tested on Apple Silicon with macOS. Install [Wavelet from npm](https://www.npmjs.com/package/@goforgedev/wavelet) in a POSIX shell.

```sh
npm install --global @goforgedev/wavelet
wvl --version
mkdir wavelet-hello && cd wavelet-hello
printf 'module Hello\nexport main\nfn main() -> Int { 6 * 7 }\n' > hello.rs.wvl
wvl run hello.rs.wvl
```

The program prints `42`. Change the expression and run it again.

To keep Wavelet local to an npm project, run `npm install --save-dev @goforgedev/wavelet` inside the project. Use `npx wvl run hello.rs.wvl` with the file you created above.

## Explore the examples

Download [Wavelet-0.25.0-beta.14.zip](https://github.com/goforgedev/wavelet/releases/download/v0.25.0-beta.14/Wavelet-0.25.0-beta.14.zip) for the compiler, sources and two ready-to-open browser demos in `previews/`. Extract the ZIP and enter the extracted directory. Node 26 is required for the compiler. Z3 is optional until the proof step.

```sh
shasum -a 256 -c SHA256SUMS
export PATH="$PWD:$PATH"
cd source
wvl run tests/grammar/arithmetic.rs.wvl
wvl spec test examples/lawspec/model.rs.wvl
out=$(mktemp -d)
wvl page Counter examples/browser/counter.rs.wvl -o "$out/counter.html"
wvl page TriangleCheck examples/browser/triangle.rs.wvl tests/browser/gl.rs.wvl -o "$out/triangle.html"
echo "$out"
```

Open either generated page directly. The counter draws waves, handles keyboard events and keeps the update function pure. The triangle checks WebGL pixels and texture uploads. See [browser programming](docs/browser.md) for retained state, assets and drawing.

## Everyday commands

Run `wvl run tests/grammar/arithmetic.rs.wvl` to evaluate a left-recursive arithmetic grammar. It prints `42`. The built-in runner for named `.rs.wvl` modules looks for an exported zero-argument `main`. It follows imports by declared module name, starting with files you pass explicitly, then their siblings, then the standard library. Include files from other directories explicitly. If several inputs export a main, use `--entry Module.main`.

```sh
wvl run tests/grammar/source.rs.wvl
wvl run --entry GrammarChecks.main tests/grammar/*.rs.wvl
wvl project . runner
```

The runner can follow a call across syntax views. Try the six-file example from the repository root. Both commands print `42`.

```sh
wvl run examples/armboot/six.rs.wvl
wvl run examples/armboot
```

For a single flat file, `wvl run` follows calls from the selected file to sibling functions. Pass several files explicitly to restrict the search. Passing a directory selects all its immediate Wavelet source files in sorted order. Use `wvl project . runner` for a named target in a project manifest. See [packaged targets](docs/targets.md) for the development compiler’s nine explicit targets and required platform tools. Pass [typed arguments](docs/check.md#run-with-typed-arguments) after `--`, for example `wvl run examples/conformance/trace.rs.wvl -- 84 2`.

Build and run commands [format local sources](docs/format.md) to 80 columns. Run `wvl convert --to py` to [convert the current source tree](docs/convert.md) into a new directory. Run `wvl format` on a directory tree or pass one file. Run `wvl format --install-hook` in a Git checkout to format staged Wavelet sources before every commit. Use `wvl format --check` in automation.

[Project manifests](docs/projects.md) are Wavelet programs. Try `wvl project . --list`, `wvl project . zip` and `wvl project examples/browser counter --preview`. The browser runner uses local Chrome. [Retained applications](docs/browser.md) keep their model across input events, and [binary readers](docs/encoding.md) handle bounded ZIP and shapefile data.

## Specifications and languages

[LawSpec](docs/lawspec.md) belongs to the standard library. The ZIP kit’s `lawspec` command points to the Wavelet compiler. Both commands use the same reader, example checks, property generator and verification obligations.

```sh
wvl spec graph tests/lawspec/project
wvl spec test tests/lawspec/project/application.lawspec --units tests/lawspec/project
wvl spec test tests/lawspec/units/divider.lawspec --target browser --bindings tests/lawspec/units/divider.rs.wvl
wvl spec generate compiler/lawspec/rules.lawspec --target wavelet --module LawRules
wvl spec check examples/lawspec/model.rs.wvl
wvl spec test examples/lawspec/model.rs.wvl --seed 42 --count 100
wvl spec prove examples/lawspec/model.rs.wvl
wvl exec GrammarSourceChecks.main stdlib/parsing/*.wvl tests/grammar/*.wvl
wvl exec LittleLogo.main stdlib/parsing/*.wvl examples/languages/*.wvl
```

The grammar checks print 42. [LittleLogo](examples/languages/logo.rs.wvl) defines a language, builds a typed tree and teaches a turtle to draw a square. Its flower contains 144 segments. [Grammar](stdlib/parsing/grammar.rs.wvl) provides parser combinators, named references, labeled alternatives, actions and an Earley chart for direct, indirect and nullable left recursion. [GrammarSource](stdlib/parsing/grammar_source.rs.wvl) compiles rule and token declarations with explicit whitespace. An ambiguous parse yields a single derivation. See [arithmetic](tests/grammar/arithmetic.rs.wvl) for precedence and semantic actions. The compiler uses this library for [package declarations](compiler/browser/foreign.rs.wvl) and the LawSpec reader. Regenerating all six language views is open.

## Rebuild the compiler

Run in the source root. The compiler refuses to overwrite existing files. Use `WVL_STDLIB` to point an installed compiler at another checkout's stdlib.

```sh
out=$(mktemp -d)
wvl rebuild -o "$out/stage2.cjs"
"$out/stage2.cjs" rebuild -o "$out/stage3.cjs"
cmp "$out/stage2.cjs" "$out/stage3.cjs"
```

[WaveletKit.bootstrap](compiler/driver/kit.rs.wvl) lists the inputs. Rebuild replaces the compiler modules in the seed. Its fixed host frame still supplies file and process transport, primitive bindings, bootstrap code and runtime templates. Matching bytes check reproducibility of the compiled modules under that seed. Independent bootstrap review is outstanding. Compiler emitters contain target syntax as strings. The repository also contains host adapters, release tools and test programs in their respective host languages.

Use [wvl check and wvl effects](docs/check.md) to validate sources without executing them. Use [wvl verify](docs/check.md#check-a-proof-with-the-independent-kernel) to replay a declaration’s proof across source views. The portable kit handles structured Wavelet compilation to Node, browser modules and pages, type declarations, grammars, the supported LawSpec profile and rebuilding. Set `WVL_Z3` to an absolute solver path if Z3 is outside PATH. Use `wvl --help` for commands.

## Beta scope and releases

The development formatter handles nine views. The portable runner accepts structured modules and targets Node. Browser builds emit JavaScript. The earlier reference toolchain for [Studio and its JSON exercises](docs/studio.md), the REPL and other execution profiles is separate and is excluded from this beta. [Explicitly configure a reference command](docs/check.md#reference-executable) to enable delegation.

Read the [release guide](docs/release.md) to build, verify and publish a version. The [release graph](docs/roadmap/README.md) distinguishes historical evidence from current capabilities. Full Unison parity, a clean independent bootstrap, complete LawSpec compatibility and 1.0 qualification remain open.

## License

Copyright © 2026 goforge.dev. Wavelet is available under the [MIT License](LICENSE). External tools, libraries and imagery retain their own licenses.
