# Native tail call strategies

For a direct self call, reusing a frame and making a loop describe the
same control flow. Both implementations here keep the original stack
allocation, stage every argument in order and branch to an earlier
instruction. They differ in **where the branch lands**.

* `slot` is the compiler default. Copy the staged values into the
  parameter slots and jump to the first guard or statement.
* `register` reloads the ABI registers and jumps back to the original
  parameter saves. This shares code with the first entry. It applies to
  at most eight parameters on Arm64 and six on x86-64. Wider functions
  retain slot reuse so the incoming stack argument area is untouched.

[The experiment](frame.patch) changes only native code emission in a
temporary source copy. The compiler and project stay unchanged. Compare
both or select either one with `--strategy slot|register|both`.

```sh
python3 -B tests/targets/policy/check.py "$WVL" --strategy both --rounds 20
```

Pass a compiler rebuilt from this checkout. The runner requires a native
Arm64 Mac or x86-64 Linux host, a C compiler, Git, Python and `nm`. It
rejects other hosts. To repeat measurements with a retained experimental
compiler, add `--register-wvl PATH`. The comparison checks that the
register version actually reduces the helper size on both workloads.

Before timing, each compiler must pass the million-step recursion,
argument order, contract, overflow, independent artifact and linear
ownership checks. Each timed child has at most 1 MiB of stack. All
outputs must match the independently known answers. Each executable runs
once to warm up. Subsequent rounds alternate order. Reported wall times
include process startup and exit. Function sizes come from the distance
between the measured helper and the following entry symbol.

## Measurement on January 1, 2027

On Apple M5 Max, macOS 26.4, compiler source at `85c3684`, the
[20 paired rounds](arm64-macos.json) gave these median wall times.

| Workload | Slot | Register | Slot bytes | Register bytes |
| --- | ---: | ---: | ---: | ---: |
| 20,000,000 increments | 60.20 ms | 106.30 ms | 140 | 132 |
| 20,000,001 rotations | 80.24 ms | 83.63 ms | 640 | 616 |

Keep slot reuse as the default. The register path saved code space,
but slowed the counter substantially. Rotation timings overlapped.
There is no evidence here of a universal speed advantage for either
strategy. Both versions passed the functional checks under emulated
x86-64 Linux. That run supplies no native Linux performance evidence.
