# Build, test and format a Wavelet project

Start with [the counter manifest](../examples/browser/wavelet.rs.wvl). A project is an executable Wavelet module named `ProjectFile`. Its `main` function builds a [Project](../stdlib/project/manifest.rs.wvl) and returns `manifest(project)`. Run manifests only from sources you trust.

```sh
wvl project examples/browser --list
wvl project examples/browser counter --preview -- --port 5173
```

The preview serves the generated page on the loopback interface. Stop it with Ctrl-C. With a fresh output directory, the same target can produce a standalone page.

```sh
out=$(mktemp -d)
wvl project examples/browser counter --out "$out" --source-map
wvl test-page "$out/counter.html" --expect "Count · 0"
wvl project examples/browser reader
wvl project examples/browser pixels
```

The first target is the default. Use `source` and `Sources_push` to name files or globs relative to the manifest. Use `@std/` for library modules. Each pattern must match, and its results are sorted. The page and browser-test targets include the browser library automatically. The first two arguments of `Project` are the asset directory and output directory. Empty strings disable asset serving and choose a fresh temporary directory. An explicit `--out` overrides the manifest. Existing files are protected against replacement.

* `page` builds HTML. Add `--preview` to serve it. Only files underneath the configured asset root are available alongside the page.
* `browserTest` builds a page and runs it in local Chrome or Chromium. Use `WVL_CHROME` for another executable path. Provide expected text. The runner reports a nonzero exit status for missing expectations, uncaught exceptions and browser failures.
* `test` compares a Wavelet entry's printed result to the declared expectation. A mismatch fails the command.

Browser builds check all modules before pruning unused application code and foreign bindings. Public library builds keep their exports. The optional `--source-map` on a project, page, app or web build embeds source text and maps generated function starts to declarations. It is intended for development. Avoid shipping private sources.

## Run a property

Use `property(name, entry, files)` from Project. The target adds the installed LawProperty module and uses the ordinary test transport. Its entry returns Text from `forAll` or `forAllWhen`. A failed test prints the seed, trial, original input, reduced input and shrink probe count. An invalid plan or a guard that rejects every input fails the target. See the [division property](../examples/lawspec/property.rs.wvl) and [LawSpec project](../compiler/lawspec/wavelet.rs.wvl).

```sh
wvl project compiler/lawspec --list
wvl project compiler/lawspec division
wvl project compiler/lawspec property
wvl project compiler/lawspec suite
```

The project reports `sampled` for a passing division check. The other two entries test the runner and evidence reporting. Use `evaluate(name, plan, judge)` for a typed Trials result. Its judge returns AcceptTrial, RejectTrial or FailTrial for each Int. Rejected inputs do not count as successful trials and cannot become the reduced counterexample. `reproduce` repeats the campaign and compares its failure details and rejected count. This checks a deterministic scalar campaign. It cannot detect every change in the source.

```sh
wvl run --entry DivisionProperty.broken examples/lawspec/property.rs.wvl
wvl run --entry DivisionProperty.vacuous examples/lawspec/property.rs.wvl
```

Direct execution prints the return value. A project property target checks it and exits unsuccessfully for either negative example. For a browser project, [bind a JS or TS package](interop.md) with `--dependency NAME=FILE` before the browser runner's `--` separator.

## Run a LawSpec unit

The [compiler project](../compiler/lawspec/wavelet.rs.wvl) registers both a self-contained unit and a unit with a Wavelet adapter. From this checkout, use the [matching build](format.md#bootstrap-from-the-previous-npm-release).

```sh
wvl project compiler/lawspec rules
wvl project compiler/lawspec counter
```

Import `specTest` from Project. Call `specTest(name, unit, profile, bindings)` with a .lawspec path, a target such as "js" or "browser", and a Sources vector of binding and implementation files. Use `Sources_empty()` for a self-contained unit. Paths are relative to the manifest. This runs `spec test` with seed 42 and count 512. A failing law fails the project command. For other seeds, multiple units or proof options, use the [specification commands](lawspec.md).

## Drive a browser

If Chrome exits while starting, `test-page` reports the exit status or
signal and a bounded excerpt of browser stderr when available. A closed
debugging pipe rejects outstanding commands. Inspect startup diagnostics
for missing libraries before retrying the page.

Use the [root manifest](../wavelet.rs.wvl) for focused checks. Everything after `--` goes to the browser runner.

```sh
wvl project . --list
wvl project . gl -- --cycle-gl terrain --expect-attr terrain,data-state,restored
wvl project . dom -- --width 390 --height 844
wvl project . packed
wvl project . assets
wvl test-page --help
```

Use `--query` for deep links, `--offline` to fail local asset requests, and `--no-gl` to simulate an unavailable WebGL context. Set `--wait` in milliseconds. Actions execute in order. A pinch takes a center and two radii in CSS pixels. Drag and touch cancellation take start and end coordinates. `--cycle-gl` uses the loss extension on a named canvas and waits for both events. Test the application's rebuilt resources separately. The texture test reruns its pixel checks before setting the restored attribute.

`--expect` reads rendered body text. `--label` sees Canvas text drawn during the run. `--screenshot` writes a PNG. JSON reports include first contentful paint and the median and 95th percentile intervals between animation frames. These intervals include idle frames. They do not isolate application handler execution.

## Format before a commit

```sh
wvl format examples/browser/mount.rs.wvl
wvl format examples lessons
wvl format --check .
wvl format --install-hook
```

Run `wvl format` without paths to format the current directory recursively. It recognizes structured, Pythonic, ML, Logo, Elixir and Lisp filenames. It skips symlinks, VCS metadata, dependency and Wavelet build directories. Records, imports and enums in the common grammar use vertical lists. Every file ends in a newline. The formatter checks the token stream before saving and checks syntax for the structured bootstrap subset. `--stdout` accepts one file. Check mode exits 1 for pending edits and 2 for rejected source.

Install the hook once per Git checkout from a stable installation of the kit. Git stores hooks outside the tracked tree. If you already have a custom hook, chain `wvl format --staged` from it. The installer preserves other hooks. A partial commit formats the staged snapshot and keeps your unstaged edits intact. `wvl format --remove-hook` removes the installed hook. Use `wvl spec fmt` for standalone LawSpec units.

## Converted projects

A project directory must contain one `wavelet.FORM.wvl` manifest. If
several are present, pass the specific file. All seven forms share
the same Project library and target definitions.

```sh
tmp=$(mktemp -d)
wvl convert examples/browser --to py -o "$tmp/browser"
wvl project "$tmp/browser" --list
wvl project "$tmp/browser/wavelet.py.wvl" counter --out "$tmp/site"
```

Conversion preserves string literals in the manifest. For a local
pattern such as `ui/*.rs.wvl` the project runner first tries the
declared pattern. Only when it matches nothing does it retry the
suffix of the manifest, such as `ui/*.py.wvl`. For mixed sources,
use explicit paths or `ui/*.wvl`. An existing partial match never
pulls in more files from another view.

Keep the original directory layout for relative imports outside
the project. Copy any data files and LawSpec units separately.
Standard library paths under `@std/`, assets and specification
paths are used as written. A LawSpec target can call Wavelet bindings in
any view. The `.py.wvl` suffix denotes Wavelet and `.py` denotes
a native Python binding for the Python Hegel adapter.
