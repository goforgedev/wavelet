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
