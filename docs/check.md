# Check a program without executing it

Use a compiler rebuilt with the [current host](format.md). These source
commands run the Wavelet checker directly. No reference installation is
needed.

```sh
wvl check examples/live
wvl check --entry main examples/armboot
wvl effects stdlib/resources/pool.rs.wvl
```

Pass one directory or explicit source paths. A directory selects its
immediate source files in all seven views. Named modules can import
siblings and standard library modules. An unrelated sibling is indexed
by header, without reformatting its body. Selected local sources follow
the usual automatic formatting rules. Installed dependencies are read
as supplied.

A library needs no main function. Use `--entry Module.main` to require
an exported zero-argument entry with a supported result. For a flat
script use `--entry main` or omit the option. A successful check prints
nothing. A failing check exits nonzero. Neither command executes the
entry or requires the program's runtime capabilities.

## Interpret an effects trace

`wvl effects` runs the same checks. On success it prints tab-separated
rows for checked function bodies, including the selected dependencies.

| Column | Meaning |
| --- | --- |
| function | Qualified name |
| declared | Effects in the function signature |
| required | Effects required while checking the body, including calls |
| contracts | Contract phases visited by the checker |
| consumed | Local names consumed along the checked paths |

The report for `ResourcePool.openQueue` shows declared and required
`State`, plus a `requires` phase. `ResourcePool.completeAt` consumes
`task` and `owner`. A name can occur more than once when both branches
consume it. The trace describes static checks. It cannot predict which
branch will run or which files will be opened. A precondition recorded
under contracts can still fail at runtime.

The [acceptance suite](../tests/host/inspect.sh) checks mixed imports,
identical reports in seven views, entry selection, flat programs,
missing effects, a dropped owner, a type error and a false proof.
`wvl lint` additionally validates lowered blocks for explicitly supplied
modules. Use a target build to check backend-specific restrictions.

The 0.23 workspace, definition store and totality flags are outside this
source-file profile. They fail explicitly here. The installed reference
executable can still be invoked separately for historical workflows.

## Check the installed commands

Use the compiler you intend to run. On macOS or Linux the following
check reports the first executable for each command on PATH and
any later matches. It follows symlinks, reads package metadata and
resolves the compiler that the LawSpec wrapper would load. It never
executes another candidate to ask for its version.

```sh
./node_modules/.bin/wvl doctor
PATH="$PWD/node_modules/.bin:$PATH" ./node_modules/.bin/wvl doctor --check --json
```

With `--check`, both first matches must resolve to the active compiler
and LawSpec must be the corresponding GoForge package version. A second
copy of a compiler is reported separately even if it has the same
version. A standalone build can print the report without installing
either package. Without `--check` a mismatch is informational.

This checks POSIX executable paths. Shell aliases, command caches,
Windows command shims and package authenticity are outside its scope.
Use the [registry check](../tools/npm/verify-public.sh) to compare
downloaded archive bytes and execute the freshly installed pair.

## Check a proof with the independent kernel

```sh
wvl verify --entry CheckedFlag.pick tests/verify/flag.rs.wvl
wvl verify --entry ReadOther.after --vector Items tests/verify/other_index.rs.wvl
```

Select a declaration bearing a `proves` contract. A proof entry can take
parameters. Verification never invokes the selected function. The default
profile handles the [Boolean fragment](../compiler/kernel/boolean.rs.wvl)
and supported octet classifiers. For [indexed proofs](beta13/proof.md)
supply a local vector alias or `--vector Bytes` for the byte examples.

A source check runs first, including normal import resolution and automatic
formatting. The kernel receives that checked snapshot. It elaborates the
selected declaration, checks its evidence, and independently reconstructs
the obligation for replay. Missing declarations, missing proofs, unsupported
fragments, mismatched evidence and exhausted budgets fail verification.
A precondition alone provides no proof.

To check a translation, give the second view to `--against`.

```sh
wvl convert tests/verify/flag.rs.wvl --to py -o translated
wvl verify --entry CheckedFlag.pick tests/verify/flag.rs.wvl \
    --against translated/flag.py.wvl
```

Both modules must pass ordinary checking. Replay compares the selected
theorem and witness. Two different theorems can each be provable and
still fail this comparison. This check covers the supported declaration
and its proof dependencies. It cannot certify an entire project, host
runtime or target compiler. The receipt exists only for this invocation.

### Replay against an imported vector element type

When a vector proof needs one imported definition, pass the file that
declares it with `--provider`. For example, the
[generated collection test](../tests/verify/imported/check.sh) exposes a
pair-list helper from LawSpec and checks it together with LawNumbers.
In the test's proof directory run

```sh
kind=Pair_6_UInt16_UInt64
wvl verify --entry "LawModel.lawSlice_takeList_$kind" \
  --vector "List_$kind" model.rs.wvl --provider numbers.rs.wvl
```

`--against FILE` reuses the checked provider by default. Supply
`--against-provider FILE` as well to replay against a second pair, for
example after converting both modules to the Python syntax. The command
checks each module pair together. The kernel receives the same source
snapshots as the type checker. A changed layout can invalidate a proof
even if the second pair type checks. This path handles a single provider
in the supported vector fragment.

## Reference executable

The CLI never searches your home directory for a legacy compiler.
Commands such as Studio require an explicit reference installation.
Set `WVL_REFERENCE` to the absolute path of a different trusted
executable for those invocations. Check `wvl doctor --json` for the
configured path. Delegation writes a notice to stderr, forwards the
arguments, clears this variable for the child and preserves its exit
status. Leave it unset to reject unsupported commands and profiles.

## Run with typed arguments

Supply values in the entry function's parameter order. A single `--`
separates compiler options from values. For example, this calls
`main(84, 2)` and prints the operands followed by 42.

```sh
wvl run examples/conformance/trace.rs.wvl -- 84 2
wvl run --target go examples/conformance/trace.rs.wvl -- 84 2
wvl run examples/boolean/flip.rs.wvl -- true
```

The compiler checks the selected public entry and builds a temporary
call with typed literal arguments. The normal target checks, effects
and preconditions still apply. No source file is generated for the
call. The values can appear in compiled code. Keep secrets out of the
command line. `build` continues to take a nullary program entry.

* Use decimal integers in the signed 64-bit range. A minus sign is
  allowed. Use a single zero for zero and omit leading zeros.
* Use `true` or `false` for Bool.
* An argument to a Text parameter is one shell argument, even if it
  looks like an option or a filename. Use a single Unicode scalar for
  Char. The chosen backend must support the input and result types.
* You can supply a directory or select a module with `--entry`. Unused
  declarations in the input must also satisfy the target's type profile.
