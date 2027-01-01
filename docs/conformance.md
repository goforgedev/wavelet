# Wavelet acceptance tests

The executable tests define the behavior in scope. A change is working when
the applicable tests pass with the implementation under test. A successful
parse, generated file, build or proof of a different model cannot substitute
for running those tests.

From a clean tree, [build a matching compiler](format.md#bootstrap-from-the-previous-npm-release)
and install the [target tools](targets.md#checking-the-compiler) and Chrome.
The LiveView checks use Erlang/OTP, Elixir with Mix and Hex, rebar3
and a local Chrome installation. They fetch locked dependencies into
a temporary project. The native property checks require the corresponding
language tools and Hegel packages. See [direct implementations](hegel.md).
Run the following with the absolute path to the rebuilt compiler.

```sh
bash tests/conformance/accept.sh "$work/wvl"
```

This gate requires every target. It checks formatting, regenerates the
compiler's own LawRules, compares the bytes and runs every manifest target in
both the LawSpec and root projects. It exercises all seven syntax views,
both formatters, recursive conversion, generated tests, negative controls,
compiler diagnostics and independently executed build artifacts.
The suite exits on the first error. Missing tools or a missing emulator
fail the run. For a narrower development run, choose one of these commands.

```sh
bash tests/conformance/check.sh "$work/wvl"
bash tests/lawspec/views/check.sh "$work/wvl"
bash tests/conformance/targets.sh "$work/wvl"
```

The extended [library matrix](beta13/library.md) enables Hegel and
direct target comparisons. The [SMT consumer gate](../tests/verify/dependency.sh)
uses Z3 5.1.0 and runs separately from the solver-free kernel tests.

```sh
bash tests/verify/dependency.sh "$work/wvl"
bash tests/library/generate/packages.sh "$work/wvl" --check
WVL_LIBRARY_HEGEL=1 WVL_LIBRARY_PROFILE_LAWS=1 WVL_LIBRARY_ROUNDING=1 \
    bash tests/library/check.sh "$work/wvl"
```

## What the upstream suites contributed

These are selected contracts adapted to Wavelet. The test cases use Wavelet
implementations and independently stated expectations. Results apply to the
cases below, without implying conformance to the upstream languages.

| Source and reference tests | Executable Wavelet requirement |
| --- | --- |
| [GCC C division and remainder](https://github.com/gcc-mirror/gcc/blob/releases/gcc-15.2.0/gcc/testsuite/gcc.c-torture/execute/divmod-1.c) and [Go division](https://github.com/golang/go/blob/go1.26.5/test/divmod.go) | Signed division truncates toward zero, including a widened small minimum divided by −1. The remainder has the dividend's sign or is zero. Their combination reconstructs the input. Test zero division and signed overflow separately as traps. |
| [C++ libc++ clamp](https://github.com/llvm/llvm-project/blob/llvmorg-20.1.8/libcxx/test/std/algorithms/alg.sorting/alg.clamp/clamp.pass.cpp) | LawProperty.clamp preserves the interior, returns the nearest endpoint outside it, handles equal bounds and is idempotent. Wavelet checks values. The C++ reference identity rule does not apply. |
| [Rust Option](https://github.com/rust-lang/rust/blob/1.90.0/library/coretests/tests/option.rs) and [iterator exhaustion](https://github.com/rust-lang/rust/blob/1.90.0/library/coretests/tests/iter/adapters/zip.rs) | LawSpec list lookup at the exclusive end is absent. The fallback is used only on absence. Zero and negative values survive a present lookup. This is a lookup contract, with no claim about iterator fusion. |
| [Blood tape](https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/std/tape_tests.blood) and [generators](https://github.com/anomalyco/blood/blob/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/std/gen_tests.blood) | A failing singleton property replays with the original witness and rejects a changed reduction. This covers Wavelet scalar replay. Full generator trace persistence remains open. |
| [Rattle Euclidean arithmetic](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/tests/library/integers/euclid.rt) and [byte order](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/tests/library/integers/byte_orders.rt) | Compare a Euclidean adapter against signed remainder, including a negative divisor. ByteView reads little-endian words relative to the window and distinguishes signed from unsigned values. |
| [Go strings](https://github.com/golang/go/blob/go1.26.5/src/strings/strings_test.go), [UTF-8](https://github.com/golang/go/blob/go1.26.5/src/unicode/utf8/utf8_test.go) and [JSON numbers](https://github.com/golang/go/blob/go1.26.5/src/encoding/json/number_test.go) | Text slices round trip at scalar boundaries. ByteView rejects truncated UTF-8 at the window edge. JsonWrite output survives JsonStream decoding. A single number must consume the entire document. |

## How to read the evidence

* [Portable laws](../tests/conformance/portable.lawspec) and
  [encoding laws](../tests/conformance/library.lawspec) run on JS and Chrome
  with seeds 42 and 7331, 512 trials per quantified law. The
  [bindings](../tests/conformance/library.rs.wvl) call the library directly.
  The [runner](../tests/conformance/check.sh) also changes one behavior at a
  time. Each mutant must fail its named law. A compiler crash fails this gate.
* [Language checks](../tests/targets/semantics/check.sh) compare actual
  outputs, including lazy branches, scope, recursion and precedence. Negative
  tests require the correct diagnostic and no output artifact.
* [Native law declarations](../tests/lawspec/views/forms.rs.wvl) exercise
  Boolean case analysis and integer sampling across the nine targets.
  [Adversarial cases](../tests/targets/adversarial.sh) exercise backend
  arithmetic, evaluation order, scalar conversions and supported text.
  [Artifact tests](../tests/targets/artifacts.sh) invoke platform tools.
* The [root project](../wavelet.rs.wvl) also tests archive, shape, JSON,
  browser DOM, assets and graphics behavior. The [LawSpec project](../compiler/lawspec/wavelet.rs.wvl)
  tests its reader, formatter, property engine and compiler as Wavelet code.

When fixing a defect, add a failing witness or an implementation mutation,
verify the specific failure, fix the implementation and run the gate again.
Keep the known limits in [targets](targets.md), [distribution](distribution.md)
and [library coverage](library.md) visible when evaluating a release.
