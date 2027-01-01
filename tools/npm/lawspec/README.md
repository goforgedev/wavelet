# LawSpec for Wavelet

Use [Hegel](https://hegel.dev/) for property testing. Run `lawspec hegel FILE -o DIR` to
generate a project, then run `npm install --ignore-scripts` and `npm test`
inside it. For direct execution, install `@hegeldev/hegel@0.6.11` locally
and run `lawspec hegel FILE`. Unqualified `lawspec test` prefers a locally installed Hegel for compatible
structured specifications. Use `--engine standalone` for bounded sampling,
or `--engine hegel` to require Hegel. A failing engine is never retried with
a different sampler.

Use `lawspec check SPEC --harness PLAN` to validate an Int32 or list input strategy.
Pass the same files to `lawspec test` or `lawspec hegel` for a single
structured unit. See the [worker capacity example](https://github.com/goforgedev/wavelet/blob/main/docs/lawspec.md#select-inputs-with-a-harness).

`lawspec convert --to py --check` previews a recursive conversion.
`lawspec convert --to py` writes a fresh lawspec-py directory.
[Browse all eight syntaxes](https://github.com/goforgedev/wavelet/tree/main/examples/lawspec/views)
and [read the conversion guide](https://github.com/goforgedev/wavelet/blob/main/docs/lawspec-convert.md).
Both `lawspec` and `wvl spec` format local inputs before checking, testing,
proving, emitting or building. A suite formats its models. A graph or
`--units` command formats every loaded unit in that directory tree. Explicit
Wavelet models and bindings use their own syntax view. Installed sources in
`node_modules` are left alone. Formatting is silent so generated code and
JSON can be redirected safely. A formatting error stops the batch before
writes. A later type error or a failed law leaves the formatted source
in place.

Use `lawspec fmt --check DIR` for a read-only check or
`lawspec fmt --stdout FILE` for a preview. Both commands preserve the
original files. Run `lawspec fmt DIR` to apply the changes.

Install with Node 26 or later. The package pins its Wavelet compiler. The CLI launcher delegates to the Wavelet implementation in that package.

```sh
npm install --save-dev @goforgedev/lawspec @goforgedev/wavelet
npx lawspec --version
npx lawspec project --list
npx lawspec project rules
npx lawspec project counter
npx lawspec project division
```

Use `lawspec check example.lawspec` to check a unit. Use `lawspec emit example.lawspec --view inventory` to list binding obligations, or `--view bindings` to generate a starting module. Supply the missing implementations before passing the module to `lawspec test example.lawspec --bindings bindings.rs.wvl`. The equivalent compiler command starts with `wvl spec`.

The project command runs this application's own Wavelet manifest. The older unscoped package has its own project format and commands. Use separate installation directories for projects that depend on different executables named lawspec. The supported language profile, evidence limits and examples are in the Wavelet package under source/docs/lawspec.md.
