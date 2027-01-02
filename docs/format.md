# Formatting Wavelet source

`wvl format` recursively formats the current directory. Supply paths to narrow
the selection. Use `--check` to list changes without writing, or `--stdout` to
preview one file. Version control directories, node_modules, .wavelet, .venv,
.artifacts and target are skipped during discovery. Explicit files work in
those directories. The staged Git hook is optional.

`run`, target builds, browser builds and rebuilds format local source files as
they are read. This includes the manifest and source files used by a project
and Wavelet models and bindings compiled for LawSpec. This can update a file
even when later type checking fails. Formatting errors stop compilation.
Automatic formatting is silent on success. Installed package sources stay
read-only. Use `wvl spec fmt` separately for LawSpec syntax.

Concurrent runs, builds and projects may read the same unformatted source.
The loader formats the bytes used for import resolution. If another process
has already written exactly those formatted bytes, the loader accepts them.
A different observed change stops the load, even a trailing space. Temporary
files are renamed in the source directory after a final comparison. A rename
is atomic, but the comparison and rename together cannot exclude a separate
editor writing in between. Finish unrelated edits before compiling.

All [nine development forms](dialects.md) use at most 80 Unicode code points per physical line.
The printer prefers ordinary syntax breaks. If the syntax requires a single
logical line, including inside a long literal or comment, a trailing backslash
followed by a newline and a bar in column one joins the two pieces. Only
those three elements disappear. Spaces on either side remain significant.
For example, the value of this expression is `"one two"`.

```text
"one\
| two"
```

The printer checks token preservation and verifies that unfolding the result
recovers the logical source. A UTF-8 byte order mark and uniform CRLF line
endings are preserved. Diagnostics refer to logical lines. Use a matching
compiler when opening a source tree that uses continuations.

## Check the command line

Run `bash tests/format/cli.sh /absolute/path/to/wvl` to check automatic writes,
errors, Unicode strings, CRLF and the seven conversions. The formatter suites
are `wvl project . format`, `wvl project . views` and `wvl project . lisp`.

## Bootstrap from the previous npm release

Use Node 26, npm and Bash at the repository root. If the installed seed
is beta.15, use this route to include the file and browser host fixes.
Plain rebuilds keep the seed's host unchanged.

```sh
work=$(mktemp -d)
npm install --prefix "$work" --ignore-scripts @goforgedev/wavelet@0.25.0-beta.15
bash tools/convert/from-beta15.sh "$work/node_modules/.bin/wvl" "$work/wvl"
python3 -B tests/host/loading.py "$work/wvl"
```

The last check uses a local Chrome or Chromium installation. It injects
concurrent edits to an imported module, builds projects in parallel and
checks startup failures before running a real browser page.

For a beta.12 seed use the following route. The script updates
the previous host to use Wavelet's typed Hegel domain check and the
native list and record generator, source inspection, proof replay and paired
calculation builds. The first rebuild also takes the kernel modules,
RunArguments and JsonWrite as explicit inputs. It compares
the complete executable with its self-rebuild. A plain beta.12 rebuild
keeps the old host preference for standalone sampling of nested data.
The upgrade also removes implicit reference toolchain discovery.
Run `bash tests/host/reference.sh "$work/wvl"` on the rebuilt CLI to verify
that an old home-directory installation cannot intercept commands.

```sh
work=$(mktemp -d)
npm install --prefix "$work" --ignore-scripts @goforgedev/wavelet@0.25.0-beta.12
bash tools/convert/from-beta12.sh "$work/node_modules/.bin/wvl" "$work/wvl"
export WVL_STDLIB="$PWD/stdlib"
"$work/wvl" rebuild -o "$work/second"
cmp "$work/wvl" "$work/second"
```

Use the [acceptance tests](conformance.md) before relying on the build.

### Which bytes are trusted?

The [bootstrap check](../tools/host/bootstrap.cjs) accepts the published
beta.12 `wvl.cjs` bytes, identified by SHA-256
`b6c750c0d2baf0e9c8653342a84f7da1e7ca7cff7f1ac099f6c605144cda331e`.
The registry package and the GitHub release tarball gave this same value.
The script copies the verified bytes to private scratch space before
running them. It rejects a version-reporting replacement without invoking it.

The alternative beta.15 route pins the complete executable to SHA-256
`a5b94f482e8388b0ff7c6b37b802bdd7d6188dc3cbe2797982c891152a3f0c37`.
Both paths apply [the same host update](../tools/host/loading.cjs) and
verify the final transport identity.

A rebuild replaces the code between the two Wavelet section markers.
The primitive definitions, runtime prefix and host transport lie outside
those markers. Inspect a candidate with the following command.

```sh
node tools/host/bootstrap.cjs inspect "$work/wvl"
```

This verifies the inherited runtime prefix and primitive ABI against
beta.12. The two additional hashes identify the newly generated compiler
and the entire trailing transport for comparison. The host changes during
the upgrade and must stay identical on a second rebuild. The transport
runs with the permissions of Node, including direct filesystem access.
These checks detect drift. They depend on the initial compiler, the
checkout, Node and the bootstrap script itself.
