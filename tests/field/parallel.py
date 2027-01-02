"""Race four CLI loads on each of eight fresh sources in scratch storage."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import os
import shutil
import subprocess
import sys
import tempfile
import threading

wvl = Path(shutil.which(sys.argv[1])).resolve()
source = "module A\nexport main\nfn main() -> Int { 42 }\n"
with tempfile.TemporaryDirectory() as directory, ThreadPoolExecutor(4) as pool:
    root = Path(directory)
    env = dict(os.environ, WVL_REFERENCE=str(root / "disabled"))
    file = root / "a.rs.wvl"
    file.write_text(source)
    subprocess.run([wvl, "format", file], check=True, cwd=root, env=env)
    formatted = file.read_bytes()
    if formatted == source.encode():
        sys.exit("The fixture must require formatting")

    def run(command):
        start.wait(timeout=10)
        return subprocess.run([wvl, *command], cwd=root, env=env,
                              capture_output=True, text=True, timeout=30)

    failures = 0
    for mixed in (False, True):
        errors = 0
        for trial in range(8):
            start = threading.Barrier(4)
            file.write_text(source)
            commands = [["run", file.name]] * 4
            if mixed:
                output = root / f"out-{trial}.cjs"
                commands[-1] = ["build", "--target", "js", file.name,
                                "-o", output]
            for cmd, result in zip(commands, pool.map(run, commands)):
                if result.returncode or (
                    cmd[0] == "run" and result.stdout.strip() != "42"
                ):
                    errors += 1
                    print(trial, cmd[0], result.returncode,
                          result.stderr.strip(), file=sys.stderr)
                elif cmd[0] == "build":
                    value = subprocess.check_output(
                        ["node", output], cwd=root, timeout=10)
                    if value.strip() != b"42":
                        sys.exit("The artifact returned the wrong value")
            if file.read_bytes() != formatted:
                sys.exit(f"Noncanonical or damaged file after trial {trial}")
        label = "run and build" if mixed else "run"
        print(f"{label}: {errors} of 32 concurrent commands failed")
        failures += errors
    sys.exit(int(failures > 0))
