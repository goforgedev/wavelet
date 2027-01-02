"""Compile the generated list models and check mutations in all three runtimes."""
from pathlib import Path
import os
import shutil
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[2]
wvl = Path(shutil.which(sys.argv[1])).resolve()
files = {"rust": "model.rs", "swift": "LawModel.swift",
         "haskell": "LawModel.hs"}
programs = {
    "rust": """
fn main() {
    for xs in [vec![], vec![1], vec![i32::MIN,0,0,i32::MAX],
               (0..32).collect()] {
        assert_eq!(w_lawCase1(xs.clone()), Verdict::EXPECTED);
        EXTRA
    }
}
""",
    "swift": """
let cases: [[Int32]] = [[], [1], [.min,0,0,.max], Array(0..<32)]
for xs in cases {
    precondition(w_lawCase1(xs) == .EXPECTED)
    EXTRA
}
""",
    "haskell": """
module Main where
import LawModel
import Data.Int
main :: IO ()
main = mapM_ check [[], [1], [minBound,0,0,maxBound], [0..31]]
  where check xs = if w_lawCase1 xs == EXPECTED EXTRA
                   then pure () else fail "wrong result"
"""
}
checks = {
    "rust": """let ys = vec![-3, 7];
        let mut expected = xs.clone();
        expected.extend(&ys);
        assert_eq!(w_spec_joinTo(xs,ys),expected);""",
    "swift": "precondition(w_spec_joinTo(xs,[-3,7]) == xs + [-3,7])",
    "haskell": "&& w_spec_joinTo(xs,[-3,7]) == xs ++ [-3,7]",
}
commands = {
    "rust": ["rustc", "--edition", "2024", "-Awarnings", "model.rs"],
    "swift": ["swiftc", "LawModel.swift", "main.swift"],
    "haskell": ["ghc", "-v0", "-fforce-recomp", "Main.hs"],
}


def run(*args, bad=False):
    p = subprocess.run(args, cwd=tmp, capture_output=True, timeout=90,
                       env=dict(os.environ, WVL_REFERENCE=str(tmp / "none")))
    if bad:
        if p.returncode <= 0 or p.stdout or not p.stderr.startswith(b"Wavelet:"):
            raise AssertionError(p)
    elif p.returncode:
        raise AssertionError((args, p.returncode, p.stderr[-2000:]))
    return p.stdout


targets = sys.argv[2:] or list(files)
with tempfile.TemporaryDirectory() as folder:
    tmp = Path(folder)
    good = (root / "tests/field/two.lawspec").read_text()
    (tmp / "two.lawspec").write_text(good)
    (tmp / "bad.lawspec").write_text(good.replace("Nil then b", "Nil then [1]"))
    (tmp / "loop.lawspec").write_text(good.replace("joinTo r b", "joinTo a b"))
    shutil.copy(root / "tests/property/direct/identity.lawspec", tmp)
    run(wvl, "spec", "convert", "two.lawspec", "--to", "py", "-o", "py")
    for target in targets:
        output = tmp / files[target]
        opts = ["--target", target]
        for case in ["two", "bad"]:
            code = run(wvl, "spec", "generate", case+".lawspec", *opts)
            if case == "two":
                other = run(wvl, "spec", "generate", "py/two.py.lawspec", *opts)
                if other != code:
                    raise AssertionError((target, "Python output differs"))
            output.write_bytes(code)
            verdict = "Holds" if case == "two" else "Fails"
            extra = checks[target] if case == "two" else ""
            main = programs[target].replace("EXTRA", extra).replace(
                "EXPECTED", verdict.lower() if target == "swift" else verdict)
            if target == "rust":
                with output.open("a") as source:
                    source.write(main)
            else:
                (tmp / ("main.swift" if target == "swift" else "Main.hs")).write_text(main)
            run(*commands[target], "-o", "check")
            run(tmp / "check")
        for bad in ["identity.lawspec", "loop.lawspec"]:
            run(wvl, "spec", "generate", bad, *opts, "-o", "reject", bad=True)
            if (tmp / "reject").exists():
                raise AssertionError("failed conversion wrote output")
        run(wvl, "spec", "generate", "two.lawspec", *opts, "--view", "py",
            bad=True)
        print(target, "native append, Python view, mutant and refusals passed")
