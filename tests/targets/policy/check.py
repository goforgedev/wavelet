"""Compare two native back edges in isolation. Never edit the checkout."""
import argparse
import json
import os
from pathlib import Path
import platform
import re
import resource
import shutil
from statistics import median
import subprocess
import sys
import tempfile
from time import perf_counter_ns

here = Path(__file__).resolve().parent
root = here.parents[2]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("wvl", type=Path, help="compiler rebuilt from this checkout")
parser.add_argument("--strategy", choices=("slot", "register", "both"),
                    default="both")
parser.add_argument("--register-wvl", type=Path,
                    help="reuse a compiler rebuilt with frame.patch")
parser.add_argument("--rounds", type=int, default=12)
args = parser.parse_args()
if args.rounds < 2:
    parser.error("at least two rounds are needed to alternate run order")
target = {("Darwin", "arm64"): "arm64-macos",
          ("Linux", "x86_64"): "x86_64-linux"}.get(
              (platform.system(), platform.machine()))
if not target:
    parser.error("benchmark on a native Arm64 Mac or x86-64 Linux host")


def rebuild(wvl, tmp):
    variant = tmp / "register-tree"
    for name in ("compiler", "stdlib"):
        shutil.copytree(root / name, variant / name)
    shutil.copy(root / "wavelet.rs.wvl", variant)
    subprocess.run(["git", "apply", "--no-index", here / "frame.patch"],
                   check=True, cwd=variant)
    result = tmp / "wvl-register"
    subprocess.run([wvl, "rebuild", "-o", result], check=True, cwd=variant,
                   env=dict(os.environ, WVL_STDLIB=str(variant / "stdlib")))
    return result


def code_size(binary):
    # The two fixtures put the measured helper before main. Use symbols
    # instead of file length so linker alignment cannot hide a difference.
    symbols = subprocess.check_output(["nm", "-n", binary], text=True)
    def offset(i):
        match = re.search(r"^([0-9a-fA-F]+) [tT] _?wvl_fn_" + str(i) + "$",
                          symbols, re.MULTILINE)
        if not match:
            raise ValueError("missing benchmark function label")
        return int(match[1], 16)
    return offset(1) - offset(0)


def restrict_stack():
    _, hard = resource.getrlimit(resource.RLIMIT_STACK)
    limit = 1024 * 1024
    if hard != resource.RLIM_INFINITY:
        limit = min(hard, limit)
    resource.setrlimit(resource.RLIMIT_STACK, (limit, hard))


def timed(binary, expected):
    start = perf_counter_ns()
    actual = subprocess.check_output([binary], timeout=30,
                                     preexec_fn=restrict_stack)
    elapsed = perf_counter_ns() - start
    if actual != expected:
        raise ValueError((binary, actual, expected))
    return elapsed


def compare(compilers, tmp, case, expected):
    src = shutil.copy(here / (case + ".rs.wvl"), tmp)
    samples = {name: [] for name in compilers}
    sizes = {}
    for name, wvl in compilers.items():
        path = tmp / name
        subprocess.run([wvl, "build", "--target", target, src, "-o", path],
                       cwd=tmp, check=True)
        sizes[name] = code_size(path)
        timed(path, expected)  # warmup
    if len(compilers) == 2 and sizes["slot"] <= sizes["register"]:
        raise ValueError("register re-entry did not remove redundant stores")
    for i in range(args.rounds):
        order = list(compilers)
        if i % 2:
            order.reverse()
        for name in order:
            samples[name].append(timed(tmp / name, expected))
    for name in compilers:
        print(json.dumps(dict(target=target, case=case, strategy=name,
                              function_bytes=sizes[name], wall_ns=samples[name],
                              median_ns=median(samples[name]))), flush=True)
        (tmp / name).unlink()


with tempfile.TemporaryDirectory() as directory:
    work = Path(directory)
    os.environ["WVL_REFERENCE"] = str(work / "absent")
    os.environ["WVL_STDLIB"] = str(root / "stdlib")
    baseline = args.wvl.resolve(strict=True)
    selected = {}
    if args.strategy in ("slot", "both"):
        selected["slot"] = baseline
    if args.strategy in ("register", "both"):
        selected["register"] = (args.register_wvl.resolve(strict=True)
                                if args.register_wvl
                                else rebuild(baseline, work))
    for compiler in selected.values():
        for script in ("tail.sh", "tail-owner.sh"):
            subprocess.run(["bash", here.parent / script, compiler, target],
                           check=True, stdout=sys.stderr)
    compare(selected, work, "count", b"20000000\n")
    compare(selected, work, "rotate", b"23451\n")
