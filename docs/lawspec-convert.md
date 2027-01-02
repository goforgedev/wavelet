# Convert a specification

`lawspec convert` and `wvl spec convert` use the same reader and formatter.
Run these examples independently in a directory containing specifications.
Each invocation writes a **new directory**, including for a single file.

```sh
lawspec convert --to py --check
lawspec convert --to py
lawspec convert --to rs
lawspec convert --from py --to ml
lawspec convert example.lawspec --to py
lawspec convert src --to lisp -o converted
wvl spec convert converted --from lisp --to canonical -o restored
```

Use `canonical` for plain `.lawspec`. Use `py`, `rs`, `ml`, `ex`, `lisp`,
`logo`, `java` or `law` for a suffix such as `.py.lawspec`. Omitting the path
selects the current directory recursively. Without `-o`, output goes to
`lawspec-FORM` in the working directory. The parent must exist.
Generated output directories, build caches, dependencies and symlinks are
skipped on recursive discovery. Select an output directory explicitly
to use it as the next input.

The converter first restores the shared canonical layout, projects the
requested view, parses the projection and compares the restored bytes.
It preserves comments, including declarations quoted inside comments.
Most expressions remain shared. For example, a Python-style property can
still use LawSpec's `first matching case`. Source columns can change.
Function headers may have comments after the name or a complete
parameter group, before a complete result annotation. The [Python
example](../examples/lawspec/views/py/headers.py.lawspec) preserves the
comment positions across all views. Comments inside individual tokens,
partial types or other header shapes can still prevent a projection.
Unsupported inputs,
duplicate destination names, ambiguous suffixes and file/directory
collisions stop the batch. `--check` also performs the round trip and never
writes a file. A normal run stages files beside the destination and renames
the tree after every conversion succeeds. Use a single writer per destination.

A successful conversion confirms syntax and preservation. Run
`lawspec check FILE` for semantic validation and `lawspec test FILE` for
execution. Pass `--units DIR` when imports need sibling units.
`lawspec fmt` keeps the selected view, wraps physical lines at 80 Unicode
code points and accepts `--check` for read-only checking. A trailing
backslash followed by a line starting with a vertical bar continues the
same logical line. Local inputs are formatted before validation, test,
proof, generation, emission and build.

In `.py.lawspec`, indent the result under `in`. A dedent or end of file
closes the binding. `lawspec fmt` accepts an explicit `end let` and drops
it on output. See the [pool example](../examples/lawspec/views/py/pool.py.lawspec).
When you convert back to structured LawSpec, the closing markers return.

Use [Wavelet conversion](convert.md) for `.py.wvl` and other programs.
Earlier .VIEW.lawspec files containing actual Wavelet law declarations
retain their separate execution path. Convert those as Wavelet programs
under .VIEW.wvl filenames. A declaration's tactic cannot safely be
replaced by testing a sampled predicate. `lawspec generate` produces a
Wavelet library. `lawspec emit` can also emit adapter obligations.

The [examples](../examples/lawspec/views/) contain 31 files per view.
See [matching programs and specifications](dialects.md) for the development compiler.
[The matrix](../tests/lawspec/dialects/check.py) compares all 81 pairs,
runs bindings, proves the volume laws, checks the imported project and
regenerates the compiler's own LawRules from every spelling.
