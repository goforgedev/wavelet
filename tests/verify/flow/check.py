"""Check arithmetic, one-use flow and every allowed live queue budget."""
from pathlib import Path
import os
import shutil
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[3]
here = Path(__file__).resolve().parent
wvl = Path(shutil.which(sys.argv[1])).resolve()


def command(*args, fail=""):
    p = subprocess.run(args, env=env, cwd=work, text=True,
                       capture_output=True, timeout=120)
    if fail:
        assert p.returncode > 0 and fail in p.stderr, (args, p)
    else:
        assert p.returncode == 0, (args, p)
    return p.stdout.strip()


def verify(name, source, *extra, fail=""):
    text = command(wvl, "verify", "--entry", "Budget." + name,
                   source, *extra, fail=fail)
    if not fail:
        assert name + " — kernel-checked" in text, text


def mutate(source, dest, old, new):
    text = Path(work, source).read_text()
    assert old in text
    Path(work, dest).write_text(text.replace(old, new, 1))


with tempfile.TemporaryDirectory() as directory:
    work = Path(directory)
    env = dict(os.environ, WVL_REFERENCE=str(work / "disabled"),
               WVL_STDLIB=str(root / "stdlib"))
    budget = "budget.rs.wvl"
    loop = "drain.rs.wvl"
    pool = ["pool_protocol.rs.wvl", "pool.rs.wvl"]
    for name in pool:
        shutil.copy(root / "stdlib/resources" / name, work)
    for name in [budget, loop]:
        shutil.copy(here / name, work)
    command(wvl, "convert", budget, "--to", "py", "-o", "python")
    for name in ["decrease", "request"]:
        verify(name, budget, "--against", "python/budget.py.wvl")
    print("Queue rank and ID postconditions kernel-checked and replayed")
    # The guards protect even intermediate arithmetic from overflow.
    guard = "    requires\n    {\n        left >= 1 && left <= 256\n    }"
    for old, new, why in [
        ("left - 1", "left", "proof failed"),
        ("left - 1", "left - 2", "proof failed"),
        ("left - 1", "left + 9223372036854775807", "signed overflow"),
        (guard, "", "signed overflow"),
    ]:
        mutate(budget, "wrong.rs.wvl", old, new)
        verify("decrease", "wrong.rs.wvl", fail=why)
    mutate(budget, "wrong.rs.wvl", "258 - left", "257 - left")
    verify("request", "wrong.rs.wvl", fail="proof failed")
    complete = "stop(complete(owner, task, true))"
    for old, new, why in [
        (complete, "stop(owner)", "branches consume different linear values"),
        (complete, "stop(complete(complete(owner, task, true), task, true))",
         "duplicate linear use"),
        ("fn run(budget: Int) -> Int needs { State }",
         "fn run(budget: Int) -> Int", "undeclared effects"),
    ]:
        mutate(loop, "bad.rs.wvl", old, new)
        command(wvl, "web", "Drain", *pool, budget, "bad.rs.wvl",
                "-o", "bad.mjs", fail=why)
        assert not (work / "bad.mjs").exists()
    print("Eight arithmetic, guard, ownership and effect mutations rejected")
    assert command(wvl, "exec", "Drain.main", *pool, budget, loop) == "42"
    command(wvl, "web", "Drain", *pool, budget, loop, "-o", "drain.mjs")
    observe = here / "observe.mjs"
    print(command("node", observe, work / "drain.mjs"))
    # Alter only the resulting web code, after all static checks pass.
    # A stalling rank must be caught before it can exhaust the stack.
    mutate("drain.mjs", "stall.mjs",
           'applyWavelet(M["Budget.decrease"],[v_left])', 'v_left')
    command("node", observe, work / "stall.mjs", "--observe-only",
            fail="wrong recursive rank")
    mutate("drain.mjs", "skip.mjs",
           'applyWavelet(M["ResourcePool.complete"],[v_owner,v_task,true])',
           'v_owner')
    command("node", observe, work / "skip.mjs", "--observe-only",
            fail="queue transition")
    print("Injected lowering errors detected in progress and lease completion")
