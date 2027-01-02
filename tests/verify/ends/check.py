"""Exercise the source checker and the independent term elaborator."""
from pathlib import Path
import os
import shutil
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[3]
here = Path(__file__).resolve().parent
wvl = Path(shutil.which(sys.argv[1])).resolve()
base = (here / "ends.rs.wvl").read_text()
names = ["first", "last", "firstOr", "lastOr", "append"]


def run(*args, data=None, bad=False):
    p = subprocess.run(args, input=data, text=True, capture_output=True,
                       timeout=180, env=env, cwd=work)
    if (bad and p.returncode <= 0) or (not bad and p.returncode):
        raise AssertionError((args, p.returncode, p.stdout, p.stderr))
    return p.stderr if bad else p.stdout.strip()


def verify(name, file, *args, bad=False):
    result = run(wvl, "verify", "--entry", "Ends." + name, "--vector",
                 "Items", file, *args, bad=bad)
    if not bad:
        assert "kernel-checked" in result, result
    else:
        assert "kernel-checked" not in result, result
        assert "Wavelet:" in result, result
    return result


def receipts(source, digits="22222"):
    actual = run("node", "replay.cjs", data=source)
    assert actual == digits, (digits, actual)


def change(name, old, new, replace_all=False):
    i = names.index(name)
    a = base.index("fn " + name + "(")
    b = base.find("\nfn ", a)
    if b == -1:
        b = len(base)
    segment = base[a:b]
    assert old in segment, old
    changed = segment.replace(old, new, -1 if replace_all else 1)
    return base[:a] + changed + base[b:]


def refuse(name, old, new, replace_all=False):
    src = change(name, old, new, replace_all)
    Path(work, "bad.rs.wvl").write_text(src)
    n = names.index(name)
    receipts(src, "2" * n + "1" + "2" * (4 - n))
    why = verify(name, "bad.rs.wvl", bad=True)
    assert "bad.rs.wvl:" in why and "proof" in why, why


with tempfile.TemporaryDirectory() as tmp:
    work = Path(tmp)
    env = dict(os.environ, WVL_REFERENCE=str(work / "disabled"),
               WVL_STDLIB=str(root / "stdlib"))
    # Compiler and checker sources must come from this checkout.
    kernel = root / "compiler/kernel"
    run(wvl, "compile", "EndReplay.main",
        root / "stdlib/compiler/bytes.rs.wvl",
        *sorted((root / "compiler/parser").glob("*.rs.wvl")),
        *[kernel / (f + ".rs.wvl")
          for f in ("term", "reduce", "infer", "replay", "vector")],
        here / "replay.rs.wvl", "-o", "replay.cjs")
    Path(work, "ends.rs.wvl").write_text(base)
    for payload in ("Bool", "Int", "UInt", "Char", "Text"):
        # Keep the append cursor an Int even when changing payloads.
        src = base.replace("Int", payload).replace("i: " + payload, "i: Int")
        receipts(src)
    for name in names:
        verify(name, "ends.rs.wvl")
    print("Five source declarations and 25 independent receipts passed",
          flush=True)
    # Distinct valid projections cannot reuse a receipt for each other.
    other = change("first", "xs, 0", "xs, Items_len(xs) - 1", True)
    Path(work, "other.rs.wvl").write_text(other)
    receipts(other)
    verify("first", "other.rs.wvl")
    verify("first", "ends.rs.wvl", "--against", "other.rs.wvl", bad=True)
    run(wvl, "convert", "ends.rs.wvl", "--to", "py", "-o", "python")
    for name in names:
        verify(name, "ends.rs.wvl", "--against", "python/ends.py.wvl")
    refuse("first", "> 0", ">= 0")
    refuse("first", "xs, 0", "xs, 1", True)
    refuse("first", "xs, 0", "xs, Items_len(xs) - 1")
    refuse("last", "0 <", "0 <=")
    refuse("last", "- 1", "- 2", True)
    refuse("firstOr", "== 0", "> 0")
    refuse("firstOr", "        otherwise\n    }\n    else",
           "        Items_get(xs, 0)\n    }\n    else")
    refuse("lastOr", "== 0", "== 1")
    refuse("lastOr", "- 1", "- 0", True)
    refuse("append", "i + 1", "i")
    refuse("append", "i + 1", "i + 2")
    refuse("append", "i >= 0", "i >= -1")
    print("Python replay passed, changed endpoint and 12 invalid claims refused",
          flush=True)
    main = base.replace("export\n", "export\n    main,\n") + """
fn main() -> Int {
    let empty = Items_empty();
    let single = Items_push(empty, 7);
    let pair = append(single, Items_push(single, 9), 1);
    if firstOr(empty, 3) == 3 && lastOr(empty, 5) == 5
        && first(single) == 7 && last(single) == 7
        && first(pair) == 7 && last(pair) == 9
        && firstOr(pair, 3) == 7 && lastOr(pair, 5) == 9 {42} else {0}
}
"""
    Path(work, "run.rs.wvl").write_text(main)
    assert run(wvl, "run", "run.rs.wvl") == "42"
    for name in ("first", "last"):
        body = main[:main.index("fn main()")] + (
            "fn main() -> Int {" + name + "(Items_empty())}\n")
        Path(work, "empty.rs.wvl").write_text(body)
        why = run(wvl, "run", "empty.rs.wvl", bad=True)
        assert "requires" in why or "precondition" in why, why
    print("Empty, singleton and two-element endpoint runtime checks passed")
