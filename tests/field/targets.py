"""Probe target admission only. A nonempty artifact still needs native tests."""
from pathlib import Path
import os
import shutil
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[2]
wvl = Path(shutil.which(sys.argv[1])).resolve()
targets = sys.argv[2:] or ["haskell", "rust", "swift", "ios", "android"]
failed = []
for target in targets:
    with tempfile.TemporaryDirectory() as directory:
        tmp = Path(directory)
        out = tmp / "artifact"
        if target in ("ios", "android"):
            files = ["answer.rs.wvl", "twice.rs.wvl"]
            for name in files:
                shutil.copy(root / "tests/targets" / name, tmp)
            command = ["build", "--target", target, *files, "-o", out]
        elif target in ("haskell", "rust", "swift"):
            shutil.copy(root / "tests/field/two.lawspec", tmp)
            command = ["spec", "generate", "two.lawspec", "--target", target]
        else:
            sys.exit("unknown field probe: " + target)
        p = subprocess.run([wvl, *command], capture_output=True, cwd=tmp,
                           env=dict(os.environ, WVL_REFERENCE=str(tmp / "none")),
                           timeout=90)
        if command[0] == "build":
            emitted = any(f.is_file() and f.stat().st_size
                          for f in (out, *out.rglob("*")))
        else:
            emitted = bool(p.stdout.strip())
        if p.returncode or not emitted:
            failed.append(target)
            print(target, p.returncode, p.stderr.decode(errors="replace").strip())
        else:
            print(target, "emitted output, native acceptance still required")
if failed:
    sys.exit("No working emission for " + ", ".join(failed))
