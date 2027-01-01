# Direct TypeScript Hegel tests

Use Node 26. The generated test imports the Wavelet TypeScript backend's
model.ts and your copied binding module. Node erases type annotations
while loading the files. Use trusted modules with erasable TypeScript
syntax and explicit relative import extensions.

```sh
wvl spec hegel tests/property/java/native/identity.lawspec --target ts \
  --bindings tests/property/ts/native/identity.ts --count 64 -o ts-suite
cd ts-suite
npm install --ignore-scripts
npm test
```

The first binding file exports synchronous functions with the LawSpec
adapter names. Additional binding files can supply helper modules. The
[scalar lowering limits](../../java/native/README.md) also apply here.
Use bigint for every integer, boolean for Bool and string for Text.
The generated boundary checks results at runtime. Enforce narrower
declared integer ranges in adapters. To check the static signatures,
run a recent TypeScript compiler in the generated suite.

```sh
tsc --noEmit --target es2024 --module nodenext --allowImportingTsExtensions \
  --strict --skipLibCheck model.ts
```

Change the copied implementation of copy to return zero for values at
least seven. [Hegel](https://hegel.dev/typescript) should shrink the
failure to seven. Take the blob from reproduceFailure in the output and
select the corresponding law key from laws.json.

```sh
WVL_LAW=lawCase1 WVL_REPLAY="$blob" npm test
```

The runner uses the same @hegeldev/hegel 0.6.11 client as the default
web suite. A thrown adapter exception or invalid return type stops execution
with status 3. From the checkout, run
`bash tests/property/ts/native/check.sh "$WVL"` for a full regression.
