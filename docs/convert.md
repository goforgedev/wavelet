# Convert Wavelet source trees

Run these commands in a Wavelet project. The first lists the files the
converter would produce. The second writes the Python-like Wavelet view in
a new `wavelet-py` directory.

```sh
wvl convert --to py --check
wvl convert --to py
```

The input defaults to the current directory. To select a file or directory,
pass its path. Use `--from` to select one input form and `-o` to choose a
fresh destination. For example, run these commands in this checkout.

```sh
wvl convert examples/armboot --to lisp -o demo-lisp
wvl run demo-lisp
wvl convert demo-lisp --from lisp --to rs -o demo-rs
wvl run demo-rs
```

Both runs print `42`. The supported form names are `rs`, `py`, `ml`, `logo`,
`ex`, `lisp`, `law`, `canonical` and `java`. See [matching source files](dialects.md). For example, the file
`demo-lisp/one.lisp.wvl` is a Wavelet module. To generate a platform artifact,
use the [target commands](targets.md).

## LawSpec-like Wavelet

See [sequential bindings](dialects.md#sequential-bindings) for the indented
form of `let` and the rules for converting nested declarations.

Use the `law` form for Wavelet functions written with LawSpec-style type
annotations and named block endings. Save this as `answer.law.wvl`.

```text
-- A function with an executable postcondition
function double(x of type Int) -> Int is
  requires x >= 0
  ensures result = x + x
  x * 2
end function

function main() -> Int is
  let half = 21 in
    if half > 0 then double(half) else 0 end if
  end let
end function
```

```sh
wvl run answer.law.wvl
wvl convert answer.law.wvl --to rs -o answer-rs
wvl convert answer-rs --to law -o answer-law
wvl run answer-law
```

Both executions print `42`. Calls keep parentheses and comma-separated
arguments. Use `=` for equality and `and`, `or` and `not` for Boolean operations.
A function body can be wrapped in `definition:` and `end definition`.
Newlines separate words and the formatter uses two spaces per nesting level.
Physical lines wrap at 80 Unicode code points, including `--` comments.

A proof declaration also names the tactic. The converter preserves the
corresponding Wavelet law across views.

```text
law double_flip(x of type Bool) is
  definition:
    not (not x) = x
    by cases x
  end definition
end law
```

See [the extended fixture](../tests/views/all.law.wvl) for generic functions,
Option patterns and a stack transition. A `.law.wvl` file uses Wavelet's type
system and common module header. Standalone LawSpec units keep their
`.lawspec` extension and use the LawSpec commands.

## Run the same examples in nine views

Use a rebuilt compiler from the
[Wavelet repository](https://github.com/goforgedev/wavelet).
The [examples](../tests/convert/examples) are grouped by source form.
Each directory contains the same three programs. Select each entry by
filename because two of the programs export a function called `main`.

| Python-like example | What executes |
| --- | --- |
| [seats](../tests/convert/examples/py/seats.py.wvl) | Read a granted stream, borrow a count, consume a linear batch and prove bounded seating arithmetic. |
| [index](../tests/convert/examples/py/index.py.wvl) | Use the dependent kernel to accept an empty vector at length zero and reject it at length one. |
| [report](../tests/convert/examples/py/report.py.wvl) | Query a read-only SQLite database by room name through a borrowed row view. |

For example, count two reserved seats. The bounded proof checks the
remaining capacity and the equation that relates it to the count. The
fourteen open seats are worth three credits each.

```sh
out=$(mktemp -d)
src=tests/convert/examples/py
wvl build --target js --entry Seats.main "$src/seats.py.wvl" -o "$out/seats.cjs"
printf xx > "$out/tickets"
printf '%s\n' '{"version":1,"readers":{"taken":"tickets"}}' > "$out/grants.json"
(cd "$out" && node seats.cjs --grants grants.json --audit-grants)
```

Expect `42` and an audit showing one opened and one closed reader, with
zero active resources. To try the vector example, run the following
from the repository root. Its successful result is also `42`.

```sh
wvl run tests/convert/examples/py/index.py.wvl compiler/kernel/term.rs.wvl \
    compiler/kernel/reduce.rs.wvl compiler/kernel/infer.rs.wvl
```

The vector example builds terms for the kernel at runtime. General
value-indexed types in function signatures remain outside the source
language. See the [proof limits](finite-proofs.md).

Run the [matrix](../tests/convert/matrix.mjs) with Node 26 and the compiler
path to exercise every example, including a disposable SQLite database.

```sh
node tests/convert/matrix.mjs /absolute/path/to/wvl
```

Each of the 81 source and destination pairs converts all three files,
converts back and compares both outputs with the corresponding examples.
Each pair also builds the destination's `Seats.main` and runs it with a
known reservation count. Each destination checks the vector witness and
three room queries, including an SQL-looking value that must match no row.
Negative controls deny the reader grant, break the capacity proof and
attempt to consume the batch twice.

## File handling

The command walks directories recursively in sorted order. It preserves
the directory tree, replaces a recognized suffix such as `.logo.wvl`, and
selects plain `.wvl` with `--from canonical`. Legacy bare files with
Rust-style functions remain readable. A single input file also
goes inside a new directory. The default directory is `wavelet-FORM` under
the working directory. Its parent must exist.

The converter skips symlinks, other file types, version control directories,
virtual environments, `.wavelet`, `.cache`, `.artifacts`, `.next`, `.tox`,
`__pycache__`, `node_modules`, `vendor`, `target`, `build`, `dist`, `coverage`
and the nine default output directories. You can select a skipped directory
explicitly. Put custom output directories outside the source tree if you
will convert the input again.

Both modes reject an existing output path, an empty selection, invalid UTF-8,
and collisions after Unicode normalization and lowercasing. For example,
`read.rs.wvl` and `read.py.wvl` would both become `read.ml.wvl`.
Use `--from rs` to select the first file. No output is created until all
selected files pass. New files are opened exclusively. The converter
preserves a UTF-8 BOM and uniform CRLF line endings.

## What conversion checks

The Wavelet implementation uses the shared syntax readers to read the
source, emits the requested view and applies the Wavelet formatter. It
parses the output again and compares the normalized declaration and
expression trees, common module header and comment text. A failed parse
or mismatch stops the batch. The comment marker changes with the view.
Notes on module headers, imports, exports and fields stay among those
tokens. Declaration documentation and notes from inside a function appear
together before that declaration, in source order. Standalone end notes
stay after the last declaration. Source locations, layout and spelling of
equivalent operators may change.

The converter handles flat programs, scripts, module headers, declarations,
contracts, effects, bindings and the extended examples with generic
functions, Option matches, laws and stack transitions. Bare Logo calls use
sibling declarations to find argument boundaries. A parenthesized call
provides its own boundary and can reference an imported procedure. A quoted
procedure head such as `([minus] :x :y)` names the user function even when
it shares a name with a built-in Logo operator or a special form.

Conversion checks syntax. It does not run a type checker, resolve all imports,
or execute the program. A view without a representation for a construct
can fail, for example a nested match in a Python-like expression. The
published beta.11 runner supports flat programs in all seven views.
For that release, convert named module trees back to `rs` first.

## Named modules in the development compiler

With a compiler rebuilt from this checkout, `run` and `build` accept
named modules in any supported view. Pass the directory
or name each input explicitly when a dependency uses another view.
The packaged host still looks for implicit siblings with the `.rs.wvl`
extension. Standard library lookup remains unchanged.

For example, save this as `demo/app.ml.wvl`.

```text
module Demo
import Math (twice)
export main
main : Int
main = twice 21
```

Save this as `demo/numbers.rs.wvl`.

```text
module Math
export twice
fn twice(x: Int) -> Int { x + x }
```

Both commands print 42.

```sh
wvl run demo
wvl run --target wasm demo/app.ml.wvl demo/numbers.rs.wvl
```

The compiler normalizes named modules in memory before ordinary import,
visibility and type checks. [Regression tests](../tests/views/modules.sh)
check every view, mixed inputs, comments, ambiguous entry points and
private imports. A converted project can run directly from its new
[manifest view](projects.md#converted-projects).
Include project data and other non-Wavelet files separately. Manifest
strings, import literals and asset references are preserved.

## Verify the compiler

A compiler with `convert` retains the command during a normal
`wvl rebuild`. To verify a matching compiler from this checkout, run
these commands with a fresh scratch directory.

```sh
work=$(mktemp -d)
export WVL_STDLIB="$PWD/stdlib"
wvl rebuild -o "$work/wvl"
"$work/wvl" rebuild -o "$work/again"
cmp "$work/wvl" "$work/again"
bash tests/convert/check.sh "$work/wvl"
bash tests/views/check.sh "$work/wvl"
```

The tests run a seven-view program and check all 81 extended source and
destination pairs, a named Unicode module, collision handling, filtering,
long comments, formatting and malformed input.

When starting with the beta.12 npm seed, run
`bash tools/convert/from-beta12.sh wvl "$work/wvl"` in place of the first
rebuild to update the host directory filter as well as the compiler.

To check the Atlas browser application, pass a fixed copy of the
application's `wavelet` directory to the integration test. For Atlas versions
that import `legacy-camera`, include `parity/map/legacy.mjs` and set
`WVL_ESBUILD` to the absolute path of the installed esbuild executable.

```sh
bash tests/convert/atlas.sh "$work/wvl" /path/to/atlas/wavelet
```

The test converts each view back to Rust-like Wavelet, compares the resulting
files with a direct `rs` conversion and builds the classic page directly from
each converted tree, comparing the HTML with the reference. It writes only to a temporary directory.

## Generic functions over portable scalars

[Choices](../examples/scalars/choices.rs.wvl) declares a selector over
one type parameter and a lookup over two. [Selector](../examples/scalars/main.rs.wvl) uses
Bool, Char and Int in one call chain. Run it in another view with

```sh
wvl convert examples/scalars --to py -o selector
wvl check --entry Selector.main selector
wvl run --entry Selector.main selector
```

The output is 42. The Python-flavored declaration uses
`def choose[T](useFirst: Bool, first: T, second: T) -> T:`.
The Rust-flavored declaration uses `fn choose<T>`. Either call below
selects the same instance in the Python view.

```py
choose[Int](valid, 42, 0)
choose(valid, 42, 0)
```

In Rust syntax write `choose::<Int>(valid, 42, 0)` for an explicit call.
A two-parameter lookup can use a Char key and an Int value, or an Int
key and a Boolean value. In the Python view, these calls agree.

```py
lookup[Char, Int](mark, '+', 42, 0)
lookup(mark, '+', 42, 0)
```

Text can be either the key or the payload. These calls return the
same label on JS, TypeScript, Go, BEAM, the JVM and .NET.

```py
lookup[Text, Text]("é📚", "é📚", "目录", "unknown")
lookup("é📚", "é📚", "目录", "unknown")
```

Wasm and the two machine-code targets reject a reachable Text
signature. A word-only caller can still import the same generic library.

Give all type arguments or let the compiler infer them all. The two
parameters must be distinct names, though both may resolve to the same
type. The compiler checks all four instances of a single parameter
and all sixteen ordered pairs of two parameters. Even an unused definition
must pass each check. For example, returning a constant
integer as T fails the Bool check. Declared effects, contracts, visibility
and grant checks apply to each concrete body.

A parameter is one uppercase ASCII letter. Only an argument whose declared
type varies with that parameter supplies evidence. Literals, parameter and
local names, common scalar operations and nested calls with a known result
can guide selection. The regular checker then validates every argument.
Use an explicit argument when there is no such evidence. The compiler
does not infer a type from an expected result alone. This profile excludes
records, resource handles and higher-order type arguments. It does
not implement general constrained polymorphism or type classes.

[The regression suite](../tests/targets/scalars.sh) runs flat programs and
named modules in all seven views and executes explicit and inferred calls
on all nine targets. Its mutation changes the fallback and must change the
result. Invalid bodies, mismatched arguments, inaccessible imports and a
missing capability declaration must fail before emitting a Go artifact.

## Closed choices for record and resource parameters

[The shop example](../examples/constrained/) declares two allowed types
for each function. The type names resolve in the declaring module.

```rust
fn pass<T: Part or Goods>(x: T) -> T
{
    x
}

fn move<T: Amount or Token>(x: T) -> T
{
    x
}
```

In the Python view the first signature is
`def pass[T: Part or Goods](x: T) -> T:`. Call `pass(Part(20))` to
infer a specialization or `pass[Goods](Goods(22))` to select it explicitly.
An imported caller sees the same two choices. Only positions that change
between signatures supply evidence. No inference uses a return context.

The compiler checks both bodies, even if the caller only uses one.
In the example, Amount and Token are linear. Moving a value into
the function transfers ownership. Reusing the original or dropping
the returned value fails compilation.

This syntax accepts one parameter and two distinct named alternatives.
It provides neither open-ended bounds nor type classes. Existing
unconstrained scalar declarations retain their four or sixteen instances.
[Run the checks](../tests/targets/constrained.sh) to exercise all seven
source views, all nine targets and malformed implementations.
