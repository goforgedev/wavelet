# Test a C# implementation with LawSpec

Run from the Wavelet repository with .NET SDK 10 and a compiler that
includes the direct CLR adapter. The first build restores
[Hegel](https://hegel.dev/csharp/) 0.4.11 from NuGet unless cached.

```sh
d=tests/property/clr/direct
wvl spec hegel "$d/identity.lawspec" --target clr --bindings "$d/Counter.cs" \
    -o suite --seed 42 --count 64
cd suite
bash test.sh
```

The generated project runs without Node, the Wavelet compiler or a
separate checker process. Edit the copy of `Counter.cs` in `suite` and
run `bash test.sh` again to test a new implementation. For example,
change `copy` to return `x >= 7 ? 0 : x`. The first law should fail
and shrink to 7. `laws.json` maps the law names to their keys.

```sh
WVL_LAW=lawCase1 WVL_REPLAY="$blob" bash test.sh
WVL_LAW=lawCase1 WVL_CASE=7 bash test.sh
```

Use the value printed after `reproduction blob:` with the same generator
version and law. Both modes require `WVL_LAW`. Set only one of
`WVL_REPLAY` and `WVL_CASE`. The latter selects a single signed Int32
example. The
built checker exits 0 for success, 1 for a counterexample or 3 for a
runtime error, bad configuration or failed health check. Build failures
are reported separately by the SDK.

## Binding contract

The first binding file must name a class in the global namespace. Use
static methods named for the LawSpec functions. Extra C# files can supply
dependencies. Units with no external functions need no bindings.

| LawSpec arguments or result | CLR type |
| --- | --- |
| Int8, Int16, Int32, Int64, UInt8, UInt16, UInt32 | `long` |
| Bool | `bool` |
| Text | Non-null `string` |

Draws respect each integer range. Implementations must honor their
declared result ranges. Only use trusted source files and packages.
Support covers scalar units without additional library imports. Lists,
records, handles and qualified binding modules require another adapter.

The generator compiles the checked law bodies with Wavelet's CLR backend
using a scalar verdict. It links each marked wrapper to the generated
method or copied C# implementation. A missing or repeated link slot
stops generation. The C# compiler checks the final calls on build.
Regenerate after a change to the compiler or the law source.

Run `bash tests/property/clr/direct/check.sh /absolute/path/to/wvl` from
the checkout for the positive suite, shrinking, replay, exception and
missing-binding tests.
