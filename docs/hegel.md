# Running LawSpec with Hegel

Use [Hegel](https://hegel.dev/) for new property suites. The official
[TypeScript library](https://hegel.dev/typescript) runs the Hegel engine in
Node. Each draw goes straight into a compiled Wavelet law. The engine sees
the values, including individual elements of lists, and can shrink them.
The LawSpec source remains the definition of the test.

## Test an implementation directly

Use a compiler matching this checkout. The generated test calls the supplied
implementation in its own process. Java, Go, .NET, Python and Rust use
their own test runtimes after generation. The JavaScript and TypeScript
projects run in Node 26. The JS generator uses Node's experimental type
stripping API. Generation itself runs in the Node compiler host.

```sh
d=tests/property/java/native
lawspec hegel "$d/identity.lawspec" --target java --bindings "$d/MyImpl.java" -o jvm-laws
bash jvm-laws/test.sh
```

The [Java example](../tests/property/java/native/README.md) runs four
properties on the JVM. Edit the copy of MyImpl.java in the generated
directory to try a faulty implementation. The original test source is
unchanged. See [the native test gate](../tests/property/native.sh).

| Target | Implementation and execution | Replay |
| --- | --- | --- |
| [java](../tests/property/java/native/) | Static methods on the first Java class, Maven and JDK | Hegel blob or exact case |
| [go](../tests/property/go/native/) | Functions in package main, Go tests | JSON arguments |
| [clr](../tests/property/clr/direct/) | Static methods in the C# class, dotnet | Hegel blob or exact case |
| [ts](../tests/property/ts/native/) | TypeScript exports | Hegel blob |
| [js](../tests/property/js/native/) | ESM exports from .js or .mjs | Hegel blob |
| [python](../tests/property/direct/) | One .py module, pip install -r requirements.txt and python runner.py | WVL_CASE |
| [rust](../tests/property/direct/) | One .rs module with a public function, cargo run | WVL_CASE |

The first five profiles link scalar law bodies using the corresponding
backend. Unknown types, imports and link shapes fail generation. The
Python and Rust profiles accept a single quantified Int32 comparison
law with one external function over 1–32 Int32 arguments or an
unbound unary comparison. Use the adapter
name in the specification, for instance `copy` in
[identity](../tests/property/direct/identity.lawspec).
Their generator inspects the parsed verdict tree, preserves discard and
rejects wider adapters. A false copy that returns zero from seven onward
shrinks to seven. Set `WVL_CASE=7` to replay that example.

[Call order](../tests/property/direct/choose.lawspec) uses two draws
and calls `first` twice in opposite orders. A Python implementation is
`def first(a, b): return a`. The equivalent Rust function is
`pub fn first(a: i32, _b: i32) -> i32 { a }`. Returning the second
argument shrinks to `[0,1]` with seed 42 in both languages. Replay
with `WVL_CASE='[0,1]'` in quantified variable order. The
[tests](../tests/property/direct/parameters.sh) also pass the same draw
twice. Replay then takes one value. These scalar adapters use 1–32 draws
and require a single declared function with a signed Int32 result.

Java, Go, .NET, Python and Rust also support one list of Int32 or a
record with up to 32 signed Int32 leaves and 32 record levels in a
single comparison law with a matching
external function. The original declaration determines the widths.
The checked LawModel determines which field or length is compared.
Python and Rust draw lists up to 32 elements. The JVM, .NET and Go use
their Hegel list generators. Each record has one draw per Int32 leaf.
Unsupported shapes fail during generation.

* For [the length example](../tests/property/direct/list.lawspec), supply
  Python `def size(xs): return len(xs)` or Rust
  `pub fn size(xs: &[i32]) -> i32 { xs.len() as i32 }`. Python receives a
  fresh list. Mutation cannot change the expected length or replay.
* For [the point example](../tests/property/direct/point.lawspec), supply
  a Python `Point` constructor accepting named fields and a `first(p)`
  function. In Rust supply `pub struct Point { pub x: i32, pub y: i32 }`
  and `pub fn first(p: Point) -> i32 { p.x }` in the bindings module.

* In [Java](../tests/property/java/native/structured.sh), supply
  `static int size(java.util.List<Integer> xs)` or a top-level
  `record Point(int x, int y) {}` and `static int first(Point p)`.
  The list is unmodifiable. Wavelet checks the name, order and type of
  the record components. Select `WVL_LAW=lawCase1` with either the Hegel
  reproduction blob in `WVL_REPLAY` or a compact array in `WVL_CASE`.
* In [Go](../tests/property/go/native/structured.sh), use package main.
  Supply `func size(xs []int32) int32` or `type Point struct {x, y int32}`
  and `func first(p Point) int32`. The implementation gets a separate slice.
  Select `WVL_LAW=lawCase1` and set `WVL_REPLAY='[[0,1]]'` for the point.
  The outer array represents the argument list.

* In [.NET](../tests/property/clr/direct/structured.sh), put the static
  methods on the class named by the binding file. Use
  `static int size(int[] xs)` or a public positional
  `record Point(int x, int y)` and `static int first(Point point)`.
  The checker passes a clone of each array and constructs a record by
  parameter name. Use `WVL_LAW=lawCase1` with `WVL_CASE='[0,1]'` or the
  reported Hegel blob in `WVL_REPLAY`.

```sh
lawspec hegel tests/property/direct/point.lawspec --target clr \
    --bindings tests/property/clr/direct/Adapter.cs -o clr-point
bash clr-point/test.sh
```

The [native gate](../tests/property/direct/structured.sh) changes the
projection to read y and the length implementation to truncate at two.
With seed 42 both engines reduce the examples to `[0,1]` and `[0,0]`
respectively. Replay a failing project with `WVL_CASE='[0,1]'` followed
by `python runner.py` or `cargo run` in its directory. Use compact signed
decimal JSON arrays in field declaration order. Invalid inputs and
passing replays return 3. A reproduced falsification returns 1.
The [box example](../tests/property/direct/bounds.lawspec) has two
`Point` fields and a depth. The compiler reads the declarations before
width erasure, enumerates leaves in declaration order and reconstructs
each nested value using the native type. Both corners need independent
draws. `laws.json` records `first.x`, `first.y`, `last.x`, `last.y` and
`depth` in replay order. A projection of `last.x` in place of `first.x`
shrinks to `[0,0,1,0,0]` with seed 42 in all five runtimes. Use
`WVL_REPLAY='[[0,0,1,0,0]]'` for Go. The other four take
`WVL_CASE='[0,0,1,0,0]'`. Java and .NET also replay their Hegel blob.
The [layout gate](../tests/property/direct/layout.sh) rejects an unused
Int64 leaf and 33 draws, and checks the metadata for 32.

### Named integer inputs

For a single Int32 input and one binding, Java, C#, Go, Python, Rust,
JavaScript and TypeScript projects accept a literal set, an inclusive
range or [finite weights](lawspec.md#exercise-an-uncommon-input) via `--harness PLAN.lawspec`. The law and its guard stay unchanged.
The generated project keeps the strategy in `laws.json`.

[Compare seven runners](../tests/property/direct/ranges.sh) using the
same copy function. It handles 1, 2 and 8 correctly and returns zero for
all other values. The first plan tests only those three numbers. The
second draws from 8 through 80. All seven reduce the failure to 9
and reproduce it. The JavaScript and TypeScript runners replay a Hegel
blob. The others accept the exact input without Node present.
The final plan substitutes a rare 9 into a weighted choice of ordinary
and boundary values. The test checks all eight slots in each generated
project, then requires the failing 9 and its replay.

### Named list inputs

Pass `--harness PLAN.lawspec` alongside a single comparison law over
`List Int32` and a binding in Java, C#, Go, Python or Rust. The
[plan syntax](lawspec.md#select-inputs-with-a-harness) is the same as for
JS. Each bound integer is drawn once by the native Hegel engine. A row
such as `[x, y, x]` uses the same value at both ends, including during
shrinking. The emitted `laws.json` records the numeric draw plan.

Run the [five-runtime test](../tests/property/direct/strategies.sh) to
see how changing only the plan exposes a faulty size function. Two
three-item rows pass. Adding `[x, x]` falsifies the law at `[0,0]`.
All five tools replay that case with Node absent from PATH. The JVM
and .NET also replay the Hegel blob with a changed seed. Explicit case
replay tests the law directly, even for values outside the sampling plan.


### A variable list inside a record

[Batch](../tests/property/direct/batch.lawspec) checks a record with an
offset and a nested record containing an item list followed by a kind.
The guard compares the offset with the kind. The adapter receives the
declared record layout. Each invocation gets a fresh list, so a binding
can consume the items without changing the next invocation or the oracle.
Java receives an unmodifiable list.

For replay, read the fixed Int32 leaves in declaration order, then the
items. The generated `laws.json` records this order as `offset`,
`rows.kind`, `rows.items[]`. With seed 42 the false claim that every
batch has width zero shrinks to `[0,0,0]`. The first two zeros satisfy
the guard and the third is a single item. Select `WVL_LAW=lawCase1` and
`WVL_CASE='[0,0,0]'` in the failing project. Go uses
`WVL_REPLAY='[[0,0,0]]'`. Java and .NET can also replay a Hegel blob.

The [native check](../tests/property/direct/batch.sh) runs all five
implementations without Node on the execution path. It includes a
full-width 34-word replay. Records support up to 32 fixed Int32 fields
and two independently drawn lists of zero to 32 Int32 items each.

[Transfer](../tests/property/direct/transfer.lawspec) uses the same
nested record twice, with no fixed fields. For two lists, replay reads
the fixed fields, the first length, the first list and the remaining
items as the second list. For example, `[1,-2,17]` means `[-2]` followed
by `[17]`. Both lengths are checked before the implementation runs.
A third list is rejected at generation time.

The [five-runtime check](../tests/property/direct/transfer.sh) guards
against shortening the list. Calling the adapter before checking the
guard is an error. The false claim that the new length is always zero
shrinks to `[0,0]` with seed 42. This represents an empty prior list and
a new list with one zero. Replay with `WVL_CASE='[0,0]'` or, for Go,
`WVL_REPLAY='[[0,0]]'`. The same test replays two 32-element lists and
rejects negative lengths, truncated payloads and oversized tails.

### Multiple native record laws

A unit may contain several quantified comparison laws over the same
structured input and observer. Run the generated project's `bash test.sh`
to check all laws in order. Each law gets its own native project. Select
one with `WVL_LAW=lawCase2 bash test.sh`. A replay requires a selection.
The parent `laws.json` maps keys to the original titles. Each child
contains its own binding and replay metadata. Generation stages the
whole directory before publishing any output. A rejected second law
therefore leaves no incomplete first project.

[The native suite](../tests/property/direct/suite.sh) uses two
independently drawn lists inside a nested record. It runs a guarded
passing law and a false law, verifies the minimized case and replays only
the second law on all five native profiles. Rust uses a distinct binary
name for each law so shared Cargo output directories cannot reuse the
first executable. The launcher needs Bash and each target's tools.
Set `PYTHON` to the interpreter with Hegel installed for the Python test.

### Opaque native draws

For [an opaque ticket](../tests/property/direct/ticket.lawspec), define
`lawDraw_Ticket(index, seed)` and `read(ticket)` in the binding.
The former returns the binding's own Ticket type. The latter returns
a signed Int32. Hegel varies two signed Int32 values independently
and the binding receives them as signed 64-bit integers on statically
typed hosts. Python uses integers. These are generated inputs, separate
from the campaign seed. Only these inputs enter the shrink and replay
data. Keep the constructor deterministic and free of external effects.

[The five adapters](../tests/property/direct/handles.sh) implement
different private representations and replay a deliberately broken
property at `[0,0]`. The supported shape has one directly quantified
handle and one observer. Nested opaque fields, general handle equality
and arbitrary chains of effectful operations remain unsupported.

### Guards and discarded cases

The [native guard tests](../tests/property/direct/domains.sh) restrict
the first corner to `first.x <= last.x`. The implementation throws on
out-of-domain calls. All five runners complete 100 trials. Changing the
guard to `first.x < first.x` must report filtering exhaustion with a
nonzero exit. It cannot yield a passing test or a counterexample.

The two binder spellings `of type` and `::` share an annotation parser.
A harness selecting values for `start` overrides just that field. The
generator still computes `stop` and `focus` from the earlier draws.

For [list cuts](../examples/lawspec/views/py/cuts.py.lawspec), the JS model
draws the list first. It measures the current draw again during shrinking
so the second value stays inside the interval. In `laws.json`, `#0` means
the length of the first input and `!#0` marks a strict endpoint. Changing
the second claim to `index != 1` shrinks to a list of two zeros and
index one. The regression requires byte-identical replay of the draw.

The [JS model regression](../tests/property/guards.sh) also selects
dependent offsets above 81,000 without relying on chance. Both Hegel
and standalone sampling previously exhausted this input. Changing the
claim to forbid a focus of 81,237 produces
`[81234,81238,81237]` at seed 42, and the Hegel blob reproduces the
same draw. These constructive dependencies apply to the Wavelet model
runner. Direct native adapters still evaluate guards on drawn values.

For a regular structured test, `lawspec test FILE` prefers Hegel when
the client is installed in the current project and the domain is
supported. Use `--engine hegel` to require it or `--engine standalone`
for self-contained sampling. Selecting a code target explicitly runs
its standalone tests. Use `hegel --target NAME -o DIR` for a native
project. A failed Hegel run stays failed, including a filtering error.

## Run a suite

Use Node 26 and a matching pair of GoForge tools. In a Wavelet checkout,
[bootstrap the compiler](format.md#bootstrap-from-the-previous-npm-release)
first. Install Hegel locally in the project where the command will run.

```sh
npm install --save-dev --save-exact @hegeldev/hegel@0.6.11
lawspec hegel tests/conformance/portable.lawspec \
  --bindings tests/conformance/bindings.rs.wvl --seed 42 --count 512
wvl spec hegel tests/lawspec/views/forms.rs.wvl
```

Use `--units DIR` to resolve named imports. Supply all binding modules,
including their explicit library dependencies, as for a browser build.
Commands format local inputs first. A failure, an invalid test or excessive
filtering produces a nonzero status. No engine fallback is automatic.

## Save a project

```sh
lawspec hegel tests/conformance/portable.lawspec \
  --bindings tests/conformance/bindings.rs.wvl -o portable-hegel
cd portable-hegel
npm install --ignore-scripts
npm test
```

The output directory must be new. It contains the generated Wavelet
declarations, the compiled module, the law names and declared types in
`laws.json`, an npm manifest and the Hegel runner. No Wavelet compiler is
needed for subsequent runs. Commit the npm lockfile for consistent installs.
The direct runner supports examples, Bool, Text, signed integers up to 64 bits,
unsigned integers through 32 bits and lists of those types. For models
without external bindings the Wavelet runner also generates UInt64
(including list elements) from an unsigned 64-bit BigInt draw. It maps
the exact decimal value into the model before checking the law.
The [replay check](../tests/property/guards.sh) shrinks a false bound
to 9223372036854775808 and reproduces the same digits. Opaque handles
and arbitrary-precision Integer still need generator support. This path uses structured
LawSpec or native law declarations in any of the seven syntax views.

The default JavaScript engine can also draw local, nonrecursive records,
enums without payloads, Maybe and nested lists in a self-contained
structured unit. An enum draw uses its declaration index. A checked
constructor in the Wavelet model enforces the bounds. Replay against
the same model since reordering constructors changes their indices.
See the [finite witness example](../examples/lawspec/views/py/choice.py.lawspec)
and [nested enum inputs](../tests/property/choices.lawspec). The compiler
supplies constructor field types and checked guard functions. Other
targets retain their documented profiles. Try the [ordered intervals
example](../tests/lawspec/refined/ordered.lawspec).

```sh
lawspec hegel tests/lawspec/refined/ordered.lawspec --seed 42 --count 512
bash tests/property/guards.sh /path/to/wvl
```

For a guarded pair of Int32 values, including two-field records, Hegel
draws across the original integer widths. When the guard rejects the
pair, a second draw selects from known eligible candidates, if any.
The generator checks a bounded grid near zero, at signed limits and
around up to eight numeric literals in checked field and refinement
predicates. A surviving input still passes the original law's guard.
Only the guard is used to choose replacements. No binding implementation
is probed to populate the grid.

The grid can miss legal inputs. In that case ordinary generation and
Hegel's filtering checks still apply. Excessive filtering fails the run
and does not establish that a predicate is unsatisfiable. The regression
also checks an interval above 81,000, two independent seeds, failure of
deliberately false properties and exact replay of their minimized draws.

To reproduce a counterexample, copy the blob from the engine's
`reproduceFailure` message and select the reported law. For example, after
running the intentionally false [threshold fixture](../tests/property/threshold.lawspec)
with `-o`, the following command repeats the failure with the printed blob.

```sh
WVL_LAW=lawCase1 WVL_REPLAY="$blob" npm test
```

Keep the generated program and the same engine version for replay.
[Hegel is in beta](https://hegel.dev/compatibility). Reproduction blobs
are engine data. The smaller failing input is useful as a permanent example.

## Use a native test runner

The default JS project for a unary Int32 law also includes optional process-based Hegel frontends. These differ from the direct projects above.
Choose the law from `laws.json`. For the portable suite above, lawCase2
checks the quotient and remainder identity.

```sh
export WVL_CHECK="$PWD/check.mjs" WVL_LAW=lawCase2
export WVL_SEED=42 WVL_COUNT=100
(cd go && go test -count=1 .)
(cd rust && cargo run --quiet)
(cd python && uv run --python 3.12 --with-requirements requirements.txt runner.py)
(cd clr && dotnet run --project HegelTest.csproj)
(cd java && mvn -q -B org.apache.maven.plugins:maven-dependency-plugin:3.8.1:build-classpath -Dmdep.outputFile=classpath && \
  javac -cp "$(cat classpath)" LawCheck.java && \
  java --enable-native-access=ALL-UNNAMED -cp ".:$(cat classpath)" LawCheck)
```

Each frontend uses its own Hegel package to draw and shrink signed 32-bit
inputs. The checker starts Node for each value and invokes the same compiled
law. This tests the web module from those ecosystems. It leaves direct
linking to each target ABI open. The checker accepts a signed decimal input
in `WVL_CASE`. Exit 0 means the law holds, 1 means it fails, 2 discards the
draw and 3 reports a harness error. For example, run
`WVL_CASE=-7 "$WVL_CHECK"` to inspect a single case.

## Engine choice and acceptance

[Hypothesis](https://hypothesis.readthedocs.io/en/latest/quickstart.html),
[JetCheck](https://github.com/JetBrains/jetCheck),
[Rapid](https://pkg.go.dev/pgregory.net/rapid) and
[Proptest](https://proptest-rs.github.io/proptest/intro.html)
are useful when extending existing suites that depend on their strategies
or runners. The generated frontends use Hegel to keep one property engine.
Go additionally has a [native fuzz target](https://go.dev/doc/security/fuzz/).
Its coverage feedback observes the harness around the external checker.
For dependency-free sampling and other Wavelet backends, use
`lawspec test FILE --target TARGET`. This retains the existing standalone
sampler when requested with `--engine standalone`.

Run `bash tests/property/check.sh /absolute/path/to/wvl` to exercise real
draws, all syntaxes, imports, a rejected empty domain, a minimized failure,
blob replay and checker error codes. The [conformance gate](conformance.md)
includes this suite and requires the pinned npm package or its cache.
The language-specific tests are in [tests/property](../tests/property).
