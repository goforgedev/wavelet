# Native Go properties

Use Go 1.26.1 or newer with the pinned
[Hegel Go](https://github.com/hegeldev/hegel-go) v0.10.6 module. From the
Wavelet checkout, generate tests from the same LawSpec unit as the Java
example.

```sh
wvl spec hegel tests/property/java/native/identity.lawspec --target go \
  --bindings tests/property/go/native/identity.go --count 64 -o go-suite
cd go-suite
bash test.sh
```

Supply regular Go files in package main with functions named after the
LawSpec adapter declarations. The Wavelet scalar types Int, Bool and Text
map to int64, bool and string. Adapters must honor the declared integer
ranges and supply valid UTF-8. Keep files self-contained or provide local
helper files with additional binding options. A unit with no adapters
needs no source files. Test code runs with local process permissions.

The checked scalar lowering and its limits are shared with the
[Java suite](../../java/native/README.md). The Wavelet Go backend
produces the law implementation. Each link slot resolves once to a
direct Go call. The compiled test binary runs the properties and Hegel
together. Go validates call signatures while building the suite.

To try a failure, change the copied implementation of copy so that all
values at least seven return zero. Rerun `bash test.sh`. Hegel shrinks
the failing example to seven. The Go runner prints a JSON array of
typed arguments beside WVL_REPLAY. To replay those exact values once,
use the law key from laws.json.

```sh
WVL_LAW=lawCase1 WVL_REPLAY='[7]' bash test.sh
```

The runner reports a replay mismatch if the property now passes. This
argument format is specific to Go. It is independent of Java's Hegel
reproduction blobs. The Go runner uses the normal go test exit status
for failures and distinguishes implementation panics in diagnostics.

Run `bash tests/property/go/native/check.sh "$WVL"` from the checkout
to exercise the generated CLI output, Go calls, shrinking, replay and
infrastructure error handling.


## Structured inputs

A separate checked projection supports a single Int32 list or flat
Int32 record in one comparison law. Read the [signature and replay
instructions](../../../../docs/hegel.md) and run
`bash tests/property/go/native/structured.sh "$WVL"` from the checkout.
The [test](structured.sh) changes only the external implementation to
exercise shrinking and replay.
