# LawSpec in Wavelet

Use [Hegel](hegel.md) for property testing. Run `lawspec hegel FILE -o DIR` to
generate a project, then run `npm install --ignore-scripts` and `npm test`
inside it. For direct execution, install `@hegeldev/hegel@0.6.11` locally
and run `lawspec hegel FILE`. Unqualified `lawspec test` prefers a locally installed Hegel for compatible
structured specifications. Use `--engine standalone` for bounded sampling,
or `--engine hegel` to require Hegel. A failing engine is never retried with
a different sampler.

`lawspec convert --to py --check` previews a recursive conversion.
`lawspec convert --to py` writes a fresh lawspec-py directory.
[Browse all nine syntaxes](https://github.com/goforgedev/wavelet/tree/main/examples/lawspec/views)
and [read the conversion guide](https://github.com/goforgedev/wavelet/blob/main/docs/lawspec-convert.md).

The design decision `DEC-wavelet-lawspec` puts specification, verification and property testing in the standard library. [LawCommand](../compiler/driver/lawspec.rs.wvl) calls the same operations available to Wavelet programs. The kit's `lawspec` executable is an alias for `wvl spec`. It needs no standalone LawSpec installation, npm project or adapter generator.

## Run the compiler as a project

Use the [LawSpec manifest](../compiler/lawspec/wavelet.rs.wvl) to select the structured reader, unary API, finite checks, [property testing](projects.md#run-a-property), suite reporting or seven-view replay. Run all targets from the source root with the matching development kit.

```sh
set -eu
wvl project compiler/lawspec --list | cut -f1 | while read -r name
do
    wvl project compiler/lawspec "$name"
done
```

The dedicated solver checks below use separate process grants. The project does not require a solver. Use the [bootstrap script](format.md#bootstrap-from-the-previous-npm-release) for the first build from beta.7.

## Generate native list models in the development compiler

The [append law](../tests/field/two.lawspec) defines a recursive function
and tests right identity. Generate a standalone source module and call
its law directly from a native test framework.

```sh
wvl spec generate tests/field/two.lawspec --target haskell -o LawModel.hs
wvl spec generate tests/field/two.lawspec --target rust -o model.rs
wvl spec generate tests/field/two.lawspec --target swift -o LawModel.swift
bash tests/field/frameworks.sh "$(command -v wvl)"
```

Each module exports `w_lawCase1` over a list of signed 32-bit integers
and `w_spec_joinTo` for the model. Haskell uses tuple arguments. The
verdict distinguishes success, failure and discard. The [native test
projects](../tests/field/frameworks) supply the generators and runners.
Stack runs Hspec and Hedgehog, Cargo runs Proptest, and SwiftPM runs
Swift Testing over 33 deterministic lengths. Each must also report
failure after changing the base case. The [CLI checks](../tests/field/models.py)
include duplicate entries, both integer limits, a nonempty second list
and the Python view.

This first implementation projects closed list laws from the checked
Wavelet model. Its inputs must be `List Int32`. It accepts a restricted
expression subset with local functions, conditionals, list operations,
integer indices and comparisons. It rejects unknown imports, external
bindings and unsupported declarations. Sample these recursive models on
small lists. Stack depth and copying grow with input size. Native runtime
assertions on helper contracts carry no formal proof status. The generated
files contain callable models. Full standalone project generation, native
adapter parity, metadata and replay remain open in the [migration
plan](roadmap/field-report.md).

## Write laws in any Wavelet view

See [sequential bindings](dialects.md#sequential-bindings) for the indented
form of `let` and the rules for converting nested declarations.

The [development views](dialects.md) are `canonical`, `rs`, `py`, `ml`,
`logo`, `ex`, `lisp`, `law` and `java`.
A [common reader](../compiler/driver/lawspec.rs.wvl) lowers the parsed
declarations to one checked LawSpec unit. Start with
[the two executable laws](../tests/lawspec/views/forms.rs.wvl). In the
LawSpec-like Wavelet syntax, the Boolean example looks like this.

```text
function flip(x of type Bool) -> Bool is
  (not x)
end function

law double_flip(x of type Bool) is
  definition:
    (flip(flip(x)) = x)
    by cases x
  end definition
end law
```

```sh
out=$(mktemp -d)
wvl convert tests/lawspec/views/forms.rs.wvl --to law -o "$out/model"
wvl spec emit "$out/model/forms.law.wvl" --view unit
wvl spec test "$out/model/forms.law.wvl" --target browser --count 512
wvl spec generate tests/lawspec/units/named.lawspec --view py -o "$out/lib.py.wvl"
bash tests/lawspec/views/check.sh "$(command -v wvl)"
```

For a mixed directory of LawSpec units, name the source `name.VIEW.lawspec`.
A module name becomes the unit name. Anonymous input defaults to
`properties`. Ordinary `.lawspec` files retain structured LawSpec syntax.
A Rust-like module returning a serialized unit is still supported.

Direct declarations accept pure helper functions and single-parameter laws
over Bool, Int (Int64) and Text. Use `by test` for sampling or `by cases x`
to require the predicate for both Boolean values of x. Invalid tactics,
effects and unsupported declarations are errors. Richer record, handle,
import and adapter contracts use structured units. See the
[formatter](law-format.md) and [acceptance criteria](conformance.md).

## Generate a Wavelet library

With the rewritten kit on your path, run the following from the source root.

```sh
out=$(mktemp -d)
wvl spec generate compiler/lawspec/rules.lawspec --target wavelet --module LawRules -o "$out/rules.rs.wvl"
cmp stdlib/lawspec/structured/rules.rs.wvl "$out/rules.rs.wvl"
wvl spec test compiler/lawspec/rules.lawspec
wvl project . lawspec
```

[The compiler rules](../compiler/lawspec/rules.lawspec) define operator precedence, floating point operator selection, numeric compatibility, safe integer widening, container naming, list operations and sample selection. The idempotence law checks that literal types stabilize after one pass. The LawSpec parser and code generator import the [generated module](../stdlib/lawspec/structured/rules.rs.wvl) directly. Edit the specification, regenerate into a new file and review the difference before replacing the checked-in output. Rebuild the compiler, repeat generation, and require the same bytes. The checked-in output lets a prior compiler build the new reader before it can regenerate those rules itself.

The kit's `lawspec generate`, `wvl spec generate` and `wvl spec emit FILE --target wavelet` share one generator. Wavelet is the default and only library target. The default module name is `LawModel`. With no output path, the CLI writes source to stdout. A plain `spec emit FILE` still produces a runnable test program. Library generation does not execute the laws.

A structured library exposes the last unit's visible functions as `spec_NAME` to avoid collisions with Wavelet primitives such as `read`. Each law becomes a numbered `lawCaseN` in source order starting at 1. Pass its quantified inputs in declaration order. The `LawVerdict` variants are `LawHolds()`, `LawFails()` and `LawDiscarded()`. A discarded input failed the guard. Callers choose their inputs directly, so a library has no sampler or DOM entry point. Floating point modules need the browser target. External implementations and opaque handles still require the corresponding `Bindings` module. Without bindings the library declares its own data types.

The original scalar models export functions under the same prefix. Their checked results are `LawInt32` or `LawBool`. The constructors `LawInteger` and `LawBoolean` carry valid values. `LawIntError()` and `LawBoolError()` preserve arithmetic failure, including an out-of-range Int32 input. Use `spec test` for the scalar property runner.

Each independent consumer returns 42.

```sh
u=tests/lawspec/units
c=tests/lawspec/consumers
wvl spec generate "$u/data.lawspec" --module DataExample -o "$out/data.rs.wvl"
wvl exec UseData.main "$c/data.rs.wvl" "$out/data.rs.wvl"
wvl spec generate "$u/numbers.lawspec" --module Numbers -o "$out/numbers.rs.wvl"
wvl exec UseNumbers.main "$c/numbers.rs.wvl" "$out/numbers.rs.wvl" stdlib/lawspec/numbers.rs.wvl
wvl spec generate "$u/counter.lawspec" -o "$out/counter.rs.wvl"
wvl exec UseCounter.main "$c/counter.rs.wvl" "$out/counter.rs.wvl" "$u/counter.rs.wvl"
wvl spec generate examples/lawspec/model.rs.wvl --module Volume -o "$out/volume.rs.wvl"
wvl exec UseVolume.main "$c/volume.rs.wvl" "$out/volume.rs.wvl"
```

## Run structured LawSpec units

The Wavelet driver also accepts a subset of standalone LawSpec syntax. It reads typed units with handles, records, variants with zero or one payload, model functions, external declarations and named laws. It emits ordinary Wavelet. No standalone LawSpec executable is needed for these units.

Run these checks from this source tree. Start with the combined development seed. The compiler imports the same [unit reader](../stdlib/lawspec/structured/unit.rs.wvl), [program generator](../stdlib/lawspec/structured/program.rs.wvl) and [project resolver](../stdlib/lawspec/structured/project.rs.wvl) available to application modules.

```sh
out=$(mktemp -d)
export WVL_STDLIB="$PWD/stdlib"
wvl rebuild -o "$out/wvl"
"$out/wvl" rebuild -o "$out/again"
cmp "$out/wvl" "$out/again"
"$out/wvl" project . lawspec
u=tests/lawspec/units
"$out/wvl" spec test "$u/imports.lawspec"
"$out/wvl" spec test "$u/scopes.lawspec"
"$out/wvl" spec test "$u/qualified.lawspec"
"$out/wvl" spec test "$u/refutable.lawspec"
"$out/wvl" spec test "$u/nested.lawspec"
"$out/wvl" spec test "$u/polymorphic.lawspec"
"$out/wvl" spec test "$u/collections.lawspec"
"$out/wvl" spec test "$u/bounds.lawspec"
"$out/wvl" spec test "$u/bounds.lawspec" --target browser
"$out/wvl" spec test "$u/named.lawspec"
"$out/wvl" spec test "$u/applications.lawspec"
"$out/wvl" spec test "$u/numbers.lawspec"
"$out/wvl" spec test "$u/data.lawspec"
"$out/wvl" spec test "$u/lists.lawspec"
"$out/wvl" spec test "$u/counter.lawspec" --bindings "$u/counter.rs.wvl"
"$out/wvl" spec build "$u/counter.lawspec" --bindings "$u/counter.rs.wvl" --bindings stdlib/lawspec/property.rs.wvl -o "$out/counter.cjs"
```

`check` validates declarations and law expressions without loading an implementation. `emit` writes a test program. `test` compiles and runs the tests, returning failure for a false law or a quantified guard that never holds. Quantified cases use eight directed trials and the requested number of seeded trials. All arguments share the boundary index. Text and finite floating point samples cover a small subset of possible inputs. Use the same `--seed` and `--count` to replay. A passing run gives sampled evidence.

### Select inputs with a harness

[Bridge capacity](../examples/lawspec/views/py/harness/capacity.py.lawspec)
asks whether the first request fits an empty worker window. Keep the law
and its implementation fixed and choose either
[three boundaries](../examples/lawspec/views/py/harness/limits.py.lawspec)
or an [inclusive range](../examples/lawspec/views/py/harness/range.py.lawspec).

```sh
d=examples/lawspec/views/py/harness
unit=$d/capacity.py.lawspec
plan=$d/limits.py.lawspec
lawspec check "$unit" --harness "$plan"
lawspec test "$unit" --harness "$plan" --engine standalone \
  --bindings examples/lawspec/bridge.rs.wvl --bindings stdlib/pi/link.rs.wvl
lawspec hegel "$unit" --harness "$d/range.py.lawspec" -o campaign \
  --bindings examples/lawspec/bridge.rs.wvl --bindings stdlib/pi/link.rs.wvl
```

The plan names the unit, law and quantified input. Check both files
together. An Int32 strategy can use an inclusive literal interval, a
list of 1 to 32 literal values or a weighted combination. The standalone engine visits the list in
order before sampling. Hegel uses its integer or sampled-value generator.
The original guard still applies. For a quantified Int32 input,
the standalone engine recognizes the entire guard `n >= low and n <= high`.
Either comparison can be strict. Each endpoint can be a signed literal
or an earlier Int32 binder in the same sequence. The Wavelet model
runner for JS Hegel uses the same hints in the absence of a harness.
A partial conjunction or one branch of a disjunction cannot supply a
range. Explicit strategy selections take precedence.

In the [page offset law](../examples/lawspec/views/py/window.py.lawspec),
`stop` depends on `start` and `focus` depends on both. The generator
recomputes each interval when an earlier value shrinks. An impossible
suffix is discarded by the original guard. If no trial is eligible,
the command fails. This is a sampling rule for a specific predicate
shape. It does not establish a theorem about all inputs.

The [split and lookup laws](../examples/lawspec/views/py/cuts.py.lawspec)
use a list drawn earlier in the same quantifier. A cut may equal
`prelude.length items`. An index must be strictly smaller. An empty list
therefore admits a split at zero and no lookup. The original predicate
runs after sampling, including on replay.

A campaign only checks the selected inputs. Widen the law to 12 workers
and the three original boundaries still pass. Widen the range too and
Hegel shrinks to 9. The [test](../tests/property/harness.sh) replays that
failure. Harness selection supports one structured unit with JS Hegel
or the standalone JS and browser runners. Direct native Hegel projects also accept
[named signed integer inputs](hegel.md#named-integer-inputs) and
[bound list strategies](hegel.md#named-list-inputs) for one comparison
law. Imported unit trees and other strategies remain outside this
interface.

### Exercise an uncommon input

The [weighted plan](../examples/lawspec/views/py/harness/weighted.py.lawspec)
uses `frequency 3 usual, 1 spike`. The ordinary inputs are 1 and 2.
A spike is 8. The smallest list that preserves both the 3:1 weights
and the equal shares of 1 and 2 is `[1,2,1,2,1,2,8,8]`.

Use one through 16 positive Int32 weights with earlier named Int32
strategies. A prior weighted choice can be reused. Repeated literals
keep their multiplicity. Each component and the final draw plan must
fit 32 slots. The checker rejects a plan if the exact ratio cannot fit.
Weights apply to the slots available to the generator. Hegel may explore
and shrink them in a different order. A run has no promised sample
histogram.

### Bind a draw once and use it twice

The [sorting law](../examples/lawspec/views/py/sorting/order.py.lawspec)
checks both ascending order and `sameItems`. The latter compares the
number of occurrences of each element. Lists with the same set of values
can have different multiplicities.

```sh
d=examples/lawspec/views/py/sorting
lawspec test "$d/order.py.lawspec" --harness "$d/inputs.py.lawspec" \
  --bindings examples/lawspec/sort.rs.wvl --engine hegel --count 128
```

The [plan](../examples/lawspec/views/py/sorting/inputs.py.lawspec) binds
`x` to a small number and `y` to a boundary value. Choosing `[x, y, x]`
uses the same draw in both positions. Hegel can shrink that draw while
preserving the equality. A strategy for List Int32 can name 1–16 distinct
draws from earlier Int32 strategies, then choose among 1–16 lists. Each
list contains zero to 16 references. The
[regression](../tests/property/sorting.sh) drops a repeated element and
checks that both engines catch the loss. Hegel reproduces it at `[0,0]`.

### Apply a named law

### Examples and expectation tables in structured laws

An [inline example](../tests/lawspec/examples/values.lawspec) supplies
each quantified input once and has at least one Boolean `expect`.
The binding order may differ from the quantifier order. The input must
satisfy the field constraints, guard, parent law and every expectation.
Each example runs as a separate named case immediately after the parent.
This shifts subsequent `lawCaseN` numbers. A generated library exposes
each example as a nullary verdict function. See the [example checks and
current limits](../tests/lawspec/examples/README.md).

In an [expectation table](../tests/lawspec/examples/templates.lawspec),
each row supplies the quantified inputs and expected results in header
order. In `expect f x = result`, the type of `f x` determines the type of
the output column `result`. A failed row reports its one-based number and
inputs. Put executable examples on the concrete law that applies a
template. Examples on the template declaration itself are typechecked
with symbolic parameters and contribute no verdicts.

### Dependent fields in a quantified record

The [interval law](../tests/lawspec/refined/interval.lawspec) declares
`last of type (p of type Point where ordered first p)`. Here `p` names
the candidate last point. Its predicate can use earlier fields and total
model functions, including functions defined later in the unit. The
compiler checks the predicate as a Boolean in the declaring unit. A
binding cannot hide an earlier field or call an external adapter.

The runner checks these predicates before the quantified input guard and
the law premise. Generated law cases return `LawDiscarded()` outside the
domain. A sampled run with no eligible case fails. Nested records, tagged
alternatives, options, lists and pairs carry their input checks with them.
See the [nested test](../tests/lawspec/refined/envelopes.lawspec).
Recursive refined inputs are unsupported. These checks restrict law inputs.
They do not prove the validity of every constructor, model result or
external value in a Wavelet program.

The structured reader reuses the unary reader’s equation and signature checks. Supported prelude names are `involution`, `idempotent`, `satisfies`, `equivalent`, `left inverse`, `left inverse when` and `round trip identity is preserved`. A prelude application occupies a complete definition. Its exported law case accepts the input to the equation. A parameterized law can be a Boolean helper or carry its own quantified inputs and guard. Apply a quantified template as the entire definition of a concrete law. See [switches and lists](../tests/lawspec/units/applications.lawspec).

```
law "|A switch can flip twice| is
  definition: apply law "|involution| flip end definition
end law
```

For variants, the runner visits constructors in declaration order while the trial budget allows, then selects by seed. List samples start with lengths zero, one and two and stay within eight elements. The reader handles nested constructors, pair patterns, combinations of optional values, and lists with fixed lengths or a bound tail. It rejects unsupported patterns. A model function can take one type variable `a` as its final argument. Each use specializes the body to its argument type. Only concrete model functions have public wrappers.

The [refutable patterns](../tests/lawspec/units/refutable.lawspec) check a list's length before extracting its elements. A failed element pattern falls through to the default arm, including when a later optional payload is absent. Use a default for a list pattern that can fail on a nonempty list. In a pair of optional values a bare name can bind the entire option. A branch matching both alternatives of one slot counts toward coverage of both corresponding cases. Incomplete and fully shadowed branches are rejected.

The [list models](../tests/lawspec/units/list_models.lawspec) use structural recursion with a fixed decreasing parameter. A concrete function can call itself inside a `Cons` branch of a match on its first list parameter. It must pass that branch's unchanged tail at the same argument position. Other arguments can carry a prefix, an accumulator or another list. Reconstructing the input, switching the decreasing parameter and hiding its tail with a new binding fail the check.

Sequence operations including `length`, `map`, `filter`, `member`, `concat` and `foldLeft` can be used without the `prelude.` qualifier. Local declarations and explicit imports take precedence. A type error calling the local function still fails. Supply the qualifier to select the prelude operation directly.

The prelude includes map, filter, any, all, member, foldLeft, take, drop and fromMaybe. `Set` and `KeyVal` use immutable vectors and structural equality. Use `setOf`, `member` and `insert` for sets. For maps, use `keyValOf` with entries, `lookup`, `put` and `delete`. Replacing a value leaves the prior map intact. Equality ignores insertion order. See [collection examples](../tests/lawspec/units/collections.lawspec).

### Resolve a directory of units

```sh
dir=tests/lawspec/project
wvl spec graph "$dir"
wvl spec check "$dir/application.lawspec" --units "$dir"
wvl spec test "$dir/application.lawspec" --units "$dir"
wvl spec generate "$dir/application.lawspec" --units "$dir" --module Events
```

Use a directory containing one named unit per `.lawspec` file. Put imports immediately after the unit header. The resolver walks subdirectories, indexes declarations by unit name, checks selected names and reports duplicate units, missing dependencies and cycles with locations. The graph lists dependencies first. A successful graph checks names and ordering only. Run `check` to type-check bodies and `test` to exercise their laws.

Use `import shop.domain as prices` for qualified types and direct constructor or model calls such as `prices.Amount` and `prices.money prices.Usd`. The default alias is the last component of the unit name. A parenthesized list additionally selects unqualified names. For instance, `import shop.domain (Currency)` supports both `Usd` and `domain.Usd`. The qualified namespace excludes adapters and declarations brought in by another import. The [qualified fixture](../tests/lawspec/units/qualified.lawspec) runs two distinct currency types with a shared constructor name. Qualified callbacks, patterns and parameterized law selectors remain outside this profile.

With `--units DIR` the selected file must be inside DIR. The compiler checks the selected unit and its transitive dependencies once each. A dependency’s laws are part of the run. A problem in a shared dependency can block several entry points. Law titles must be distinct within the compiled set. Distinct units can reuse type and constructor names. The compiler qualifies later collisions in Wavelet, for example `Data_U3_Entry` and `Tag2_Active`. Source imports still use the declared names. Two unqualified imports cannot introduce the same name into one scope. An external adapter belongs to its unit. Laws in that unit can call it. Imports and total model functions cannot use it. When two units declare the same external name, later declarations receive a unit index such as `bind_u1_read`. Inspect the bindings view for the names to implement. EDN manifests and native bindings still require explicit source paths. For a [single file containing several units](../tests/lawspec/units/imports.lawspec), omit `--units` and put dependencies first.

In Wavelet, call `LawProject.resolve(files, bodies, entry)` with parallel path and text vectors. Pass a unit name for `entry` to obtain ordered source, or an empty string to inspect the whole graph. Check `Bundle_problem` before using `Bundle_code`. The [regressions](../tests/lawspec/structured.rs.wvl) cover a shared dependency, missing names, cycles and diagnostic mapping.

### Connect an implementation

Use `spec emit FILE --view inventory` to list the work for a structured unit and its dependencies. The tab-separated columns give the declaring unit, kind, original name, Wavelet name and Wavelet signature. Check the unit column when two dependencies have adapters with the same name. Equality and sampling rows appear only when the laws need them.

`spec emit FILE --view bindings` produces a Wavelet module with exports, data definitions and typed functions. Generate into a fresh file. Replace each opaque struct containing an unresolved `Implement_Data_NAME` field with its representation. Replace each `implement_NAME(...)` call with the actual implementation or provide that function. These unresolved names intentionally fail compilation until supplied. Generate the scaffold with the same entry point and `--units` directory as the test run.

```sh
out=$(mktemp -d)
u=tests/lawspec/units
wvl spec emit "$u/counter.lawspec" --view inventory -o "$out/counter.tsv"
wvl spec emit "$u/counter.lawspec" --view bindings -o "$out/counter.rs.wvl"
wvl spec test "$u/counter.lawspec" --bindings "$u/counter.rs.wvl"
```

The last command runs the completed example. To exercise your implementation, point `--bindings` at the edited scaffold instead. A nullary external takes no arguments. A model parameter of type `()` is encoded as zero. Handles and named data types have a `Data_` prefix. Alternatives use `Tag_` and can carry one typed value. If laws compare opaque handles, implement the exported `lawEqual_NAME(a: Data_NAME, b: Data_NAME) -> Bool` in your binding. For opaque handles sampled directly or inside a record, supply the exported `lawDraw_NAME(i: Int, seed: Int) -> Data_NAME`. Lists use Wavelet vectors. `Maybe` and `Either` use tagged variants. Pair fields are named `first` and `second`. The generated module needs the implementations before it can compile. See [the counter](../tests/lawspec/units/counter.rs.wvl).

Supply one `--bindings FILE.rs.wvl` per implementation source. Use the browser target for Float64 or a browser application. The browser runner includes the property sampler, builds a temporary page, runs it in headless Chrome and exits unsuccessfully on a failed law, a vacuous guard or a browser error. To retain a page for inspection, use `build`.

```sh
u=tests/lawspec/units
wvl spec emit "$u/divider.lawspec" --view bindings
wvl spec test "$u/divider.lawspec" --target browser --bindings "$u/divider.rs.wvl"
wvl spec build "$u/divider.lawspec" --target browser --bindings "$u/divider.rs.wvl" -o "$out/divider.html"
```

Small integers through UInt32 and signed Int64 use Wavelet’s signed 64-bit `Int`. [LawNumbers](../stdlib/lawspec/numbers.rs.wvl) represents Integer and UInt64 as signed decimal digits using `Exact`. Use `exact(negative, digits)` with nonempty decimal digits or `fromInt` in bindings. Integer and UInt64 support comparisons, addition, subtraction, multiplication and remainder. UInt64 arithmetic checks the result range. Explicit narrowing checks the destination range. Use `prelude.saturating` to clamp values. Include the numbers module when compiling a generated library that imports it. Browser tests load the numbers and property modules automatically.

This profile still lacks full bounded overflow checks, general numeric inference and polymorphism, exact division, multiple constructor payloads, standalone project backends, structured proof generation and shrinking. The unary model, formatter, solver and suite described below retain their existing scope.

The new reader reuses Wavelet's scanner, token positions, type utilities, formatter and property sampler. The existing unary reader uses a different grammar and stays available for the original profile.

## Write one model

[VolumeLaws](../examples/lawspec/model.rs.wvl) constructs a specification using [LawSpec](../stdlib/lawspec/api.rs.wvl). A Wavelet module exports a zero-argument main returning the serialized unit. The driver infers that entry or accepts `--entry Module.function`. A text unit in the supported LawSpec syntax can also be read directly. Treat a Wavelet model as executable code.

```sh
wvl spec check examples/lawspec/model.rs.wvl
wvl spec test examples/lawspec/model.rs.wvl --seed 42 --count 100
wvl spec prove examples/lawspec/model.rs.wvl
out=$(mktemp -d)
wvl spec emit examples/lawspec/model.rs.wvl -o "$out/properties.rs.wvl"
wvl spec emit examples/lawspec/model.rs.wvl --view lisp -o "$out/properties.lisp.wvl"
wvl spec suite examples/lawspec/model.rs.wvl --prove --seed 42 --count 8 -o "$out/suite.json"
wvl spec build examples/lawspec/model.rs.wvl -o "$out/check.cjs"
node "$out/check.cjs"
```

The model clamps a volume level to 0 through 8 and toggles mute. Repeated clamping is idempotent. Flipping twice is an involution. Change `Stable()` to `Twice()` on the clamp to see an incorrect claim fail. Both test and prove return unsuccessful exit codes on that claim.

## Choose a claim

The last argument of `law(draft, label, claim, "f")` always names the forward function. An `example` on that law checks a single call to `f`, even for a guarded law. [LawReader](../stdlib/lawspec/reader.rs.wvl) checks the signatures before any tests run.

| Claim | Required result |
| --- | --- |
| `Stable()` | `f(f(x)) = f(x)` |
| `Twice()` | `f(f(x)) = x` |
| `Satisfies()` | `f(x) = true` |
| `Equivalent("g")` | `f(x) = g(x)` |
| `Recover("g")` | Left inverse, `g(f(x)) = x` |
| `RoundTrip("g")` | Round trip, `g(f(x)) = x` |
| `RecoverWhen("p", "g")` | `g(f(x)) = x` whenever `p(x)` holds |

[The flag codec](../tests/lawspec/format.rs.wvl) demonstrates all seven. The reader accepts closed unary Int32 and Bool definitions, calls to earlier functions, conditionals, comparisons, Boolean logic and checked arithmetic. A guarded check needs at least one eligible input. An unsatisfiable guard cannot prove the claim.

Use `wvl format` for Wavelet modules and `wvl spec fmt --check FILE.lawspec` for serialized LawSpec units. The `emit --view` option presents the generated test program in `rs`, `py`, `ml`, `logo`, `ex` or `lisp`.

## Interpret evidence

* **Check** parses and type-checks the supported unit and runs declared examples. A successful check does not establish its equations.
* **Suite** combines checks across files in one [JSON report](../stdlib/lawspec/suite.rs.wvl). It records examples, finite coverage, integer property trials and optional solver results separately. Locations refer to the serialized unit. The command above produced 278 checks with no failures, including both Z3 proofs.
* **Test** lowers through [LawPortable](../stdlib/lawspec/portable.rs.wvl) to ordinary scalar Wavelet. It checks both Boolean values or eight directed Int32 cases followed by 1 to 512 generated samples. Seeds range from 1 through 2147483646. Reuse a seed and count to replay the campaign. The generated program returns 0 for success or the one-based index of the first failed law.
* **Prove** checks examples, then [LawSMT](../stdlib/lawspec/solver_smt.rs.wvl) builds consistency, definedness and negated equation queries. [LawSolver](../stdlib/lawspec/solver.rs.wvl) accepts only the exact successful three-answer transcript from Z3. An unknown result, unsupported feature, timeout, error or satisfiable negation cannot certify a law. A possible counterexample requires replay. This trusts Z3 and the encoding. There is no independent proof certificate yet.
* **Compare** checks independently implemented operations. [VolumeSpecChecks](../tests/lawspec/api.rs.wvl) compares all 256 volume inputs from −128 through 127 and both flag states against the model. A proof of a model alone gives no guarantee about another implementation.
* **Generate and shrink** arbitrary integer predicate tests through [LawProperty](../stdlib/lawspec/property.rs.wvl). The result carries a seed, trial number, original failure, smaller failing value and shrink count. Shrinking may find a local minimum. [LawFinite](../stdlib/lawspec/finite.rs.wvl) and [LawConcrete](../stdlib/lawspec/finite_reader.rs.wvl) track actual coverage. Exhaustive results extend only to the named domain. Duplicate draws, overflow and insufficient budgets cannot count as full coverage.

```sh
wvl exec VolumeSpecChecks.main stdlib/compiler/*.wvl stdlib/parsing/*.wvl stdlib/lawspec/{api,format,reader,finite,finite_reader}.rs.wvl examples/lawspec/model.rs.wvl tests/lawspec/api.rs.wvl
wvl exec UnaryLaws.main stdlib/parsing/*.wvl stdlib/lawspec/{reader,portable,finite,finite_reader}.rs.wvl tests/lawspec/unary.rs.wvl
wvl prove-spec UnaryProofs.main stdlib/parsing/*.wvl stdlib/lawspec/{reader,portable,finite,finite_reader,solver_smt,solver}.rs.wvl tests/lawspec/{unary,solver_unary}.rs.wvl
wvl exec PropertyTests.main stdlib/lawspec/{sampling,property}.rs.wvl tests/lawspec/property.rs.wvl
wvl exec PropertyTests.failureMessage stdlib/lawspec/{sampling,property}.rs.wvl tests/lawspec/property.rs.wvl
```

## Targets and boundaries

The compiler routes the same generated Wavelet tests to its normal backend. A new backend needs the scalar calling convention, signed integer operations, conditionals, recursion and a runner. It needs no LawSpec emitter. Verification runs on the build host. The development kit uses the [packaged target runner](targets.md) for these scalar programs. Install the platform tools for the requested target. The public beta.3 kit still requires the reference compiler for non-JS execution.

```sh
wvl spec test examples/lawspec/model.rs.wvl --target wasm
wvl spec build examples/lawspec/model.rs.wvl --target x86_64-linux -o "$out/check-linux"
```

Development checks covered js, ts, wasm, arm64-macos, jvm, clr, go, beam and x86_64-linux under emulation. [Six regression programs](../tests/lawspec/portable.rs.wvl) exercise correct properties, overflow, seed-dependent failures, bad examples, false laws and guarded arithmetic.

The [unary regression cases](../tests/lawspec/unary.rs.wvl) cover guarded inverses, impossible guards, overflow, round trips and differing predicates on all nine targets. After adding forward-call examples for inverse laws, all nine also accepted the flag codec and rejected a false example outside the guard. Standalone LawSpec 0.31.1 passed 22 JavaScript tests for the same codec with seed 42.

Full parity remains open for multi-argument functions, the rest of the prelude, custom quantified claims, rich data and effects, project workflows, ecosystem adapters, editor integrations and authoring models in every view.

## Nested finite claims

In [the grade example](../examples/lawspec/views/py/quantifiers.py.lawspec)
a universal inside a proposition checks every Boolean or payload-free
enum value that meets its restriction. An empty domain satisfies that
clause. It cannot make a false sibling clause pass. A witness has to
satisfy the restriction and the body. The checker rejects carriers
without a complete enumeration for these inner quantifiers. A leading
universal input still uses the ordinary test generator.

An inner name shadows its outer binding until the end of its own
quantifier. The reader accepts `there must exist a` and
`there does not exist a` in addition to `there exists` and
`there must not exist`.

## Pure ability handlers

The [indicator specification](../examples/lawspec/views/py/indicator.py.lawspec)
declares a stock indicator. A direct circuit lights up on a high signal.
An active-low circuit lights up on a low signal. Two handlers implement
the same operations. Each procedure declares the ability it uses and
each law selects a handler.

```sh
spec=examples/lawspec/views/py/indicator.py.lawspec
lawspec check "$spec"
lawspec test "$spec" --engine standalone --count 128
lawspec test "$spec" --target browser --count 128
```

Change only the first `using direct` to `using inverted`. The positive
logic law fails. The final law still selects the direct handler.

Each selected law gets a private model environment. The checker verifies
the argument and result of every operation in that environment before
generating the ordinary property. Conversion preserves the declarations
and the handler selected by each law. The initial profile supports one
closed unit with one ability, 1–16 unary operations over named primitive
types, 1–16 stateless handlers and up to 32 laws. Every declared handler
must be selected. Clause bodies are limited to 512 tokens and the
expanded model to 262,144 characters. Imports, mutable handlers,
separate harnesses and workflow scheduling remain open.

## Executable sequential workflows

Use a compiler rebuilt after beta.13. A workflow composes unary
steps. Each adapter accepts the success type of its predecessor.
A step that returns `Left` stops execution immediately and preserves
its error. Fallible steps share the workflow's declared error type.
A final plain result becomes a `Right` in a fallible workflow.

```text
workflow settle :: Int32 -> Either Text Int32 is
  initial :: Int32 -> Either Text Int32
  then finish :: Int32 -> Int32
end workflow
```

Bind the steps. The compiler generates the workflow itself.
[Order validation](../tests/lawspec/workflows/order.lawspec) uses
two external steps and [real bindings](../tests/lawspec/workflows/order.rs.wvl).
It uses concrete fields in place of the reference's constrained wrappers.
Run the example and the negative controls with a rebuilt CLI.

```sh
wvl spec test tests/lawspec/workflows/order.lawspec --engine standalone \
  --bindings tests/lawspec/workflows/order.rs.wvl --count 512
python3 -B tests/lawspec/workflows/check.py "$(command -v wvl)" --browser
```

The suite detects pricing after a validation failure, substitution of
a different error and an incorrect price limit. The checker rejects
incompatible steps, duplicate names, retries and parallel policies.
Workflow execution is unavailable inside a total model function.

### Wrappers at the adapter boundary

The [full ordering example](../examples/lawspec/ordering/) includes
a nonempty order ID, a quantity in the interval 1 to 1,000, and a
nonempty list. The generated code checks constructors and the values
crossing each bound function, including a successful record returned
inside `Right`. A validation adapter that fabricates a quantity of 1,001
fails before pricing. The compiler supports wrappers over primitives
and one concrete specialization per parameterized list wrapper in a
unit. Mixed element types are rejected.

[The nine-view test](../tests/lawspec/workflows/views.py) runs the same
11 cases in each syntax. To repeat the independent check against a
trusted standalone LawSpec checkout containing revision `7f8df8192dd8`,
run the following from the Wavelet root with a rebuilt compiler.

```sh
dir=$(mktemp -d)
git -C "$REFERENCE" show 7f8df8192dd8:examples/specs/domain_modeling.lawspec \
  > "$dir/domain_modeling.lawspec"
python3 -B tests/lawspec/workflows/domain.py "$(command -v wvl)" \
  "$dir/domain_modeling.lawspec" --browser
```
