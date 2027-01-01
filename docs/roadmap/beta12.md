# Wavelet and LawSpec 0.25.0-beta.12

[Source](https://github.com/goforgedev/wavelet/tree/v0.25.0-beta.12)
at `3f75dcd9931f411c7c0e49bac0eeb168ec85161f` produced
[these five release files](https://github.com/goforgedev/wavelet/releases/tag/v0.25.0-beta.12).
The downloaded files matched the local build byte for byte.

## Install in an empty project

Use Node 26. The GoForge LawSpec command depends on the matching Wavelet
package. The standalone reference has a different implementation and may
occupy the same command name on your PATH.

```sh
npm install --prefix "$PWD" --save-exact @goforgedev/wavelet@0.25.0-beta.12 \
    @goforgedev/lawspec@0.25.0-beta.12
./node_modules/.bin/wvl --version
./node_modules/.bin/lawspec --version
```

Both packages resolved as latest during verification. Both repository
URLs pointed to goforgedev/wavelet. The public tarballs matched the
[manifest](https://github.com/goforgedev/wavelet/releases/download/v0.25.0-beta.12/manifest.json).
The [public install check](../../tools/npm/verify-public.sh) used a fresh
cache without account credentials. It compared the installed CLI versions,
converted all 14 canonical examples to Python and back, compared both
directories byte for byte and ran the Atlas calendar and compiler rules.

## Use the GitHub archives in an empty project

```sh
v=0.25.0-beta.12
gh release download "v$v" --repo goforgedev/wavelet
shasum -a 256 -c SHA256SUMS
npm install --prefix "$PWD" --offline --ignore-scripts --no-audit --no-fund \
    "./wavelet-$v.tgz" "./goforgedev-lawspec-$v.tgz"
./node_modules/.bin/wvl --version
./node_modules/.bin/lawspec --version
```

Both locally installed commands printed 0.25.0-beta.12. The compiler
rules and counter example passed at 512 trials. The installed tools
also passed all 64 specification pairs.

## Source checks

The beta.11 [bootstrap](../../tools/convert/from-beta11.sh) produced the
same compiler as the self-hosted release build. Its SHA-256 was
`b6c750c0d2baf0e9c8653342a84f7da1e7ca7cff7f1ac099f6c605144cda331e`.

The [Linux workflow](https://github.com/goforgedev/wavelet/actions/runs/53077276438)
passed both bootstrap and conversion checks.

The [acceptance suite](../../tests/conformance/accept.sh) ran in 17
parallel groups with separate source trees on macOS Arm64. Linux x86-64
used emulation. This leaves physical Linux qualification open.

| Check | Result |
| --- | --- |
| Formatting | 741 program and specification files at most 80 characters wide |
| [Wavelet](../../tests/convert/check.sh) | 49 pairs with execution and negative tests |
| [LawSpec](../../tests/lawspec/dialects/check.py) | 64 pairs from source and again from the installed archives |
| [Hegel](../hegel.md) | Seven direct profiles with rejection, shrinking and replay tests |
| Backend checks | 56 target checks, 126 adversarial cases and nine artifacts |
| Project manifests | 39 targets, including the Wavelet implementation of LawSpec |

The [Python examples](../../examples/lawspec/views/py) illustrate the
structured subset. The [conversion limits](../lawspec-convert.md) and
[language guarantees](../guarantees.md) still apply. General dependent
source types, exhaustive I/O ownership and arbitrary native test domains
remain open. The [dependency graph](frontier.json) tracks the next work.

## Atlas directory checks

* At Atlas revision `4a292bae7`, all 141 files under
  `lawspec/frontend/laws` converted from canonical to each alternate
  syntax and back. Every restored directory matched the canonical output.
  Original file digests stayed unchanged.
* At `46f9f31c5`, all 147 Wavelet sources converted across the seven
  program syntaxes. The [classic page test](../../tests/convert/atlas.sh)
  ran by view in parallel. Each restored tree matched direct Rust-style
  output. All seven classic pages shared this SHA-256 digest.

  `23c3f5c57e5e5ab870af0b0f202d0f9896b40dbb10e29bec6efa94a1a533ca78`

These comparisons verify source conversion and page construction. Atlas
application behavior and its remaining bindings have separate tests.
