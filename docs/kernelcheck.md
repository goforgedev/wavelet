# Check a closed proof

Use a compiler rebuilt after beta.13. The CLI calls the Wavelet
[dependent kernel](../compiler/kernel/infer.rs.wvl) in the current
compiler. It needs no reference checkout or solver.

Run these commands from the repository root.

```sh
wvl kernelcheck examples/kernel/append.json examples/kernel/involution.json \
  --replay tests/host/kernel/archive.json
wvl kernelcheck --infer examples/kernel/append.json
wvl kernelcheck --normalize examples/kernel/involution.json
```

The two declarations and receipt come from the 0.23 archive. The first
uses vectors indexed by length. The second proves Boolean involution.
A declaration has exactly two fields. This short example proves that
true equals true.

```json
{"term":["refl",["Bool"],["true"]],"type":["Eq",["Bool"],["true"],["true"]]}
```

Change the last `true` to `false` and the command fails, including in
inference and normalization modes. Both modes check the declared type
before returning an additional result. The [term definitions](../compiler/kernel/term.rs.wvl)
specify the 27 constructors. Index zero refers to the nearest binder.
Only `var` and `U` take a natural-number payload. JSON input indices must
be less than 9007199254740991.

## Save and replay

Redirect a successful plain check to a file. Pass that file with
`--replay` and the same ordered declaration paths. The checker rebuilds
the report from the inputs, compares the schema, trust label, paths and
term and type digests, then checks the proofs again. It rejects replacing
one valid proof with a different proof of the same type. Formatting
changes to JSON whitespace leave the digests unchanged. Receipts do not
authenticate the author or prove that an external implementation follows
the declaration.

## Run a standalone checker

```sh
wvl kernelcheck --emit-js proofs.cjs
echo '[{"mode":"infer","term":["lam",["Bool"],["var",0]]}]' | node proofs.cjs
```

The destination must be new. The worker includes runtime primitives and
compiled kernel modules. It reads a JSON array and returns one result per
job, in order. Check each result's `ok` field. Importing the CommonJS
module gives a single-job function. Modes are `check` (the default),
`infer`, `normalize` and `identity`. The last checks a closed Boolean
endomorphism and builds a proof that it fixes both inputs. Inference
and normalization jobs take a term only. The default checking budget is
300,000 steps per operation. Worker jobs may set `fuel` up to 10,000,000.
The host stack can reject deeply nested terms sooner.

The [CLI regression](../tests/host/kernelcheck.sh) checks both the worker
and the archived receipt. To compare all seven historical declarations
with the independent Python checker, run the following against a trusted
local reference checkout. Only this optional test imports Python code
from the archive.

```sh
python3 -B tests/host/kernel/reference.py "$(command -v wvl)" "$REFERENCE"
```

Historical V4 audit replay, `--audit` and `--self-check` remain outside
this command. Use [source verification](finite-proofs.md) for
postconditions written in Wavelet.
