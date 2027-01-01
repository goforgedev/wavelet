# Direct JVM properties for a scalar LawSpec unit

Run the following commands in a Wavelet checkout. The generated tests use
JDK 22 or newer and Maven with the [Hegel Java client](https://github.com/hegeldev/hegel-java)
pinned to 0.14.7. The JVM loads its native Hegel engine through the
foreign function and memory API. Use trusted source files and dependencies.

```sh
examples=tests/property/java/native
wvl spec hegel "$examples/identity.lawspec" --target java \
  --bindings "$examples/MyImpl.java" --seed 42 --count 100 -o java-suite
cd java-suite
bash test.sh
```

The first binding filename supplies the class name. Implement static
methods with the names of the LawSpec adapter declarations in the unnamed
package. Additional Java files can supply local dependencies. A property
with no adapters needs no binding files. The script compiles all copied
Java files, then calls the implementation inside the JVM on every draw.
Node and the Wavelet compiler are only needed when generating the suite.

| Wavelet scalar | Java method parameter and result |
| --- | --- |
| Int | long |
| Bool | boolean |
| Text | String, non-null |

Use long for every lowered integer parameter, including Int32. Draws honor
the declared LawSpec ranges for signed integers through Int64 and unsigned
integers through UInt32. Bool, Text, multiple scalar arguments and
unquantified examples work too. Adapters are responsible for returning
values within their declared range. Use ordinary structured scalar units.
Additional library imports, handles, lists, records and nested adapter
modules have no native linkage in this path.

The generator replaces the model's three-way verdict with scalar functions,
then runs the Wavelet JVM compiler on the existing checked law bodies.
The link step recognizes marked scalar methods in this compiler's output.
Every slot must resolve exactly once before the project is saved. Java
compilation validates the final static calls. Update or regenerate the
tests when changing the compiler's emitted method format.

To reproduce a failure, change only the copy implementation in the
generated MyImpl.java to `return x >= 7 ? 0 : x;` and rerun the tests.
The first law should shrink to 7. Use the blob from that run with the
same generated suite and client version.

```sh
WVL_LAW=lawCase1 WVL_REPLAY="$blob" bash test.sh
WVL_LAW=lawCase1 WVL_CASE=7 bash test.sh
```

The process exits 1 on a stable counterexample and 3 on a runner error,
exception, unstable result or failed replay. Compile errors fail the shell
script before any laws run. Keys and original names are in laws.json.

From the checkout, run `bash tests/property/java/native/check.sh "$WVL"`
and `bash tests/property/java/direct/check.sh "$WVL"`. The latter exercises
the underlying Hegel API including excessive filtering. Both run the JVM
with no executables on PATH for the replay checks.


## Structured inputs

A separate checked projection supports a single Int32 list or flat
Int32 record in one comparison law. Read the [signature and replay
instructions](../../../../docs/hegel.md) and run
`bash tests/property/java/native/structured.sh "$WVL"` from the checkout.
The [test](structured.sh) changes only the external implementation to
exercise shrinking and replay.
