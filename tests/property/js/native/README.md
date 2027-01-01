# Direct JavaScript Hegel tests

Use Node 26. Provide synchronous named exports from an ES module with
a .js or .mjs extension. Put the primary binding file first and supply
any relative helper modules as additional bindings. All supplied files
are copied to the same directory. Use trusted code.

```sh
wvl spec hegel tests/property/java/native/identity.lawspec --target js \
  --bindings tests/property/js/native/identity.js \
  --bindings tests/property/js/native/text.mjs -o js-suite
cd js-suite
npm install --ignore-scripts
npm test
```

The [TypeScript scalar linkage](../../ts/native/README.md) also supplies
the JavaScript model. Generation uses Node's experimental
stripTypeScriptTypes API and may print its warning. The saved suite
contains ordinary JavaScript. Use bigint for every integer argument
and return value. Bool and Text map to boolean and string.

Only change the copied binding implementation to reproduce a defect.
Use the blob printed by Hegel with the same version and law key.

```sh
WVL_LAW=lawCase1 WVL_REPLAY="$blob" npm test
```

Run `bash tests/property/js/native/check.sh "$WVL"` from the checkout
to exercise both binding extensions, shrinking, replay and result checks.
