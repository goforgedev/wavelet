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

All seven Wavelet forms use at most 80 Unicode code points per physical line.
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

Use Node 26, npm and Bash at the repository root. The script updates
the previous host to use Wavelet's typed Hegel domain check and the
native list and record generator, source inspection and paired calculation builds. It compares
the complete executable with its self-rebuild. A plain beta.12 rebuild
keeps the old host preference for standalone sampling of nested data.

```sh
work=$(mktemp -d)
npm install --prefix "$work" --ignore-scripts @goforgedev/wavelet@0.25.0-beta.12
bash tools/convert/from-beta12.sh "$work/node_modules/.bin/wvl" "$work/wvl"
export WVL_STDLIB="$PWD/stdlib"
"$work/wvl" rebuild -o "$work/second"
cmp "$work/wvl" "$work/second"
```

Use the [acceptance tests](conformance.md) before relying on the build.
