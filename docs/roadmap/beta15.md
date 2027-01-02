# Wavelet and LawSpec 0.25.0-beta.15

[GitHub prerelease](https://github.com/goforgedev/wavelet/releases/tag/v0.25.0-beta.15)
at [804c93f](https://github.com/goforgedev/wavelet/tree/v0.25.0-beta.15).
All five downloaded files matched the locally verified release.

```sh
npm install --save-dev --save-exact \
  @goforgedev/wavelet@0.25.0-beta.15 \
  @goforgedev/lawspec@0.25.0-beta.15
npx wvl --version
npx lawspec --version
npx wvl doctor --check
```

Both packages resolved as latest when tested. Both referenced
`goforgedev/wavelet`. LawSpec pinned the corresponding Wavelet version.
The [public check](../../tools/npm/verify-public.sh) used a fresh npm cache
and no user credentials. It compared the archives, verified both commands,
ran the doctor, converted the example corpus to Python and back, and ran
the Atlas example and the compiler rules.

| npm tarball | SHA-256 |
| --- | --- |
| Wavelet | `15cb95cfe57384b92d922bc92239765493b6735bfee5ef950a524d27310e5920` |
| LawSpec | `9f25d46299bfb3686a0c0968dceabfe6ce644a699ca4521f9535f8e6cb0dcdc8` |

## Reading the same law across dialects

Compare the [Python pool](../../examples/lawspec/views/py/pool.py.lawspec)
with its [structured form](../../examples/lawspec/views/canonical/pool.lawspec).
The Python view closes a binding block on dedent or at end of file.
The previous explicit spelling is still accepted. Formatting removes it.

The [conversion tests](../../tests/dialects/pairs.py) passed 81 pairs for
each language. They checked comment retention, formatting stability, source
preservation, round trips and collision handling. The
[pool tests](../../tests/lawspec/lets/pool.sh) ran five properties in each
view and caught a stale receipt releasing a replacement slot in every view.
Hegel shrinking and replay ran separately from this standalone pool test.

The isolated packages passed 56 checks across nine execution targets.
Linux x86-64 used emulation. The [three-level assessment](beta15-frontier.md)
lists open production gates and distinguishes later development work.
