# Matching Wavelet and LawSpec files

Use Wavelet and LawSpec 0.25.0-beta.15 or later for the paired views and
grouped bindings. Install both packages at the same version. Check the
executables on your path with `wvl doctor --check`.

Each row links to a runnable implementation and its specification. The
implementation advances a historical year from 1 BC directly to AD 1.
The specification tests that boundary and a quantified comparison.

| Conversion name | Program | Specification |
| --- | --- | --- |
| `canonical` | [calendar.wvl](../examples/paired/canonical/calendar.wvl) | [calendar.lawspec](../examples/paired/canonical/calendar.lawspec) |
| `java` | [calendar.java.wvl](../examples/paired/java/calendar.java.wvl) | [calendar.java.lawspec](../examples/paired/java/calendar.java.lawspec) |
| `py` | [calendar.py.wvl](../examples/paired/py/calendar.py.wvl) | [calendar.py.lawspec](../examples/paired/py/calendar.py.lawspec) |
| `rs` | [calendar.rs.wvl](../examples/paired/rs/calendar.rs.wvl) | [calendar.rs.lawspec](../examples/paired/rs/calendar.rs.lawspec) |
| `ml` | [calendar.ml.wvl](../examples/paired/ml/calendar.ml.wvl) | [calendar.ml.lawspec](../examples/paired/ml/calendar.ml.lawspec) |
| `ex` | [calendar.ex.wvl](../examples/paired/ex/calendar.ex.wvl) | [calendar.ex.lawspec](../examples/paired/ex/calendar.ex.lawspec) |
| `lisp` | [calendar.lisp.wvl](../examples/paired/lisp/calendar.lisp.wvl) | [calendar.lisp.lawspec](../examples/paired/lisp/calendar.lisp.lawspec) |
| `logo` | [calendar.logo.wvl](../examples/paired/logo/calendar.logo.wvl) | [calendar.logo.lawspec](../examples/paired/logo/calendar.logo.lawspec) |
| `law` | [calendar.law.wvl](../examples/paired/law/calendar.law.wvl) | [calendar.law.lawspec](../examples/paired/law/calendar.law.lawspec) |

From the source root, with beta.15 or later on your path, run

```sh
export WVL_STDLIB="$PWD/stdlib"
cd examples/paired
wvl run --entry Bindings.main canonical/calendar.wvl
wvl spec test java/calendar.java.lawspec --engine standalone \
  --bindings java/calendar.java.wvl --seed 42 --count 128
wvl convert canonical --to java --check
wvl spec convert canonical --to java --check
```

The program returns 42. The [integration test](../tests/dialects/project.py)
also changes the transition so that 1 BC advances to year zero and checks
that the named law fails in every view. Remove `--check` to write new
directories named `wavelet-java` and `lawspec-java` respectively.

## Plain filenames

Plain `.wvl` uses typed functions and named endings. It accepts grouped
arguments such as `function add (x of type Int) (y of type Int) -> Int is`.
The explicit `.law.wvl` spelling remains available. Select the bare suffix
with `--from canonical`. Historical bare files with `fn` declarations
are still readable. Use `wvl convert old.wvl --to canonical` to migrate one.

A plain `.lawspec` declares a specification unit. The program supplies
`bind_nextYear`, while the law refers to `nextYear`. Only the test command
needs to connect the two. Conversion preserves the kind of source file.

## Java-style sources

A `.java.wvl` method uses `static`, a return type, typed parameters,
optional `var` bindings and an explicit final `return`. The scalar names
`long` and `boolean` represent Wavelet Int and Bool. Generic methods,
contracts, data, flow and proof syntax share the Wavelet model. Expressions
such as conditional values still follow Wavelet rules.

In `.java.lawspec`, a class names the unit and braces delimit laws and
quantifiers. [Atlas](../examples/lawspec/views/java/atlas.java.lawspec)
illustrates the shared LawSpec expressions inside these blocks.

Both files require the Wavelet toolchain. Neither is Java source for
`javac`. Choosing the [JVM target](targets.md) is a separate decision.
Source conversion cannot expand the target's supported types or effects.

## Sequential bindings

Use one indented row per binding, with the result indented under `in`.
The right side of a row can use the earlier bindings. Canonical LawSpec closes
the group with one `end let`. The formatter groups a nested chain when each inner binding is
the entire remaining expression. In `let b = a in b end let + a`, moving
the addition inside would change the scope, so that ending stays.

The following excerpt is from the [connection pool](../examples/lawspec/views/canonical/pool.lawspec).
The same ticket is handed back twice. After replacement, returning the old
ticket must leave the current holder alone.

```text
let
  a = takeSlot (beginPool (Int32 key) 1) 0
  old = (runPlan a).ticket
  b = takeSlot (giveBack a old) 0
  guarded = giveBack b old
in
  generation (runPlan b).ticket = generation old + 1
  and (runPlan guarded).status = "stale"
  and (runPlan guarded).held = 1
  and (runPlan (giveBack guarded (runPlan b).ticket)).held = 0
end let
```

Python-style LawSpec closes the body at a dedent or the end of the file.
The formatter accepts the older explicit `end let` and removes it. For
example, this is the end of the same property in `.py.lawspec`.

```text
      forall (key: UInt16):
        let
          a = takeSlot (beginPool (Int32 key) 1) 0
          old = (runPlan a).ticket
          b = takeSlot (giveBack a old) 0
          guarded = giveBack b old
        in
          generation (runPlan b).ticket == generation old + 1
          and (runPlan guarded).status == "stale"
          and (runPlan guarded).held == 1
          and (runPlan (giveBack guarded (runPlan b).ticket)).held == 0
```

All nine LawSpec views use this grouping. Compare the
[Python](../examples/lawspec/views/py/pool.py.lawspec),
[Java](../examples/lawspec/views/java/pool.java.lawspec) and
[Lisp](../examples/lawspec/views/lisp/pool.lisp.lawspec) operators.
An assignment always starts with `name =`. A Java-style binding such as
`ok = a == 5` puts a comparison on the right.

Plain and [LawSpec-style Wavelet](../tests/convert/examples/law/seats.law.wvl)
also use the block. [The plain program](../tests/convert/examples/canonical/seats.wvl)
reads a stream, closes it, then transfers a linear value. The other program
dialects keep their usual local definitions. Their scoping rules still
apply. LawSpec permits [local shadowing](../tests/lawspec/lets/grouped.lawspec).
Wavelet programs reject a second local with the same name.

Run `lawspec fmt` for specifications and `wvl format` for programs.
To review a proposed migration without writing, pass `--check` to either
command. Use beta.15 or later for these files. Beta.14 predates grouped
bindings and can erase binding line breaks.
