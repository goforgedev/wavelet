"""A browser that fails at startup must report its own diagnostic promptly."""
from pathlib import Path
import os
import shutil
import subprocess
import sys
import tempfile

wvl = Path(shutil.which(sys.argv[1])).resolve()
with tempfile.TemporaryDirectory() as directory:
    root = Path(directory)
    browser = root / "failed-chromium"
    marker = "missing browser library 4753"
    browser.write_text(f"#!/bin/sh\necho '{marker}' >&2\nexit 17\n")
    browser.chmod(0o700)
    (root / "site.html").write_text("<body>test</body>")
    try:
        p = subprocess.run(
            [wvl, "test-page", "site.html", "--offline", "--expect", "test"],
            env=dict(os.environ, WVL_CHROME=str(browser),
                     WVL_REFERENCE=str(root / "disabled")),
            timeout=8, cwd=root, capture_output=True, text=True)
    except subprocess.TimeoutExpired:
        sys.exit("Browser exited immediately but test-page hung for 8 seconds")
    if not (p.returncode > 0 and p.stderr.startswith("Wavelet: ")
            and marker in p.stderr and "node:events" not in p.stderr
            and "EPIPE" not in p.stderr):
        sys.exit(f"Missing clean browser diagnostic, exit {p.returncode}: "
                 + p.stderr[:600])
    print("Browser startup error surfaced")
