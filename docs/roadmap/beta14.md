# Wavelet and LawSpec 0.25.0-beta.14

Released on January 1, 2027 at
[`d6fd754`](https://github.com/goforgedev/wavelet/tree/v0.25.0-beta.14).
The [release](https://github.com/goforgedev/wavelet/releases/tag/v0.25.0-beta.14)
includes the manifest and checksums, the standalone zip and both package
tarballs. All five downloads matched the local artifacts byte for byte.

```sh
npm install --save-dev --save-exact \
  @goforgedev/wavelet@0.25.0-beta.14 \
  @goforgedev/lawspec@0.25.0-beta.14
npx wvl --version
npx lawspec --version
npx wvl doctor --check
```

Both [Wavelet](https://www.npmjs.com/package/@goforgedev/wavelet/v/0.25.0-beta.14)
and [LawSpec](https://www.npmjs.com/package/@goforgedev/lawspec/v/0.25.0-beta.14)
resolved as latest at verification. The public repository URL on each package
was `git+https://github.com/goforgedev/wavelet.git`. LawSpec depended on
the exact matching Wavelet version. With user credentials disabled, the
[public check](../../tools/npm/verify-public.sh) compared archives, installed
both into a new project with a fresh cache and verified the two CLI paths.
Both printed 0.25.0-beta.14. Doctor, 31 canonical to Python conversions and
back, five Atlas calendar laws and nine compiler rules passed.

| Artifact | SHA-256 |
| --- | --- |
| Wavelet npm | `0f55ee865097eec2c2e423d0e48f016157067dab728c4aeeb01968606ada4608` |
| LawSpec npm | `8f9058d65be1c75d9cf9ea2eaecd095018a31483d0341b00134fb0b56be3c8a9` |

The local release build and independent check passed. The isolated kit passed
56 target checks across nine targets. Linux x86-64 ran under emulation.
[The release frontier](three-levels.md) records supported bounds, including
local infrastructure and the absence of live cloud qualification. The new
[paired source views](../dialects.md) and grouped bindings came after this tag.
