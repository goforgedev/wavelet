"""Exercise host-side source races and browser errors against a real CLI."""
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

wvl = Path(shutil.which(sys.argv[1])).resolve()
stdlib = Path(__file__).resolve().parents[2] / "stdlib"
source = b"module A\nexport main\nfn main()->Int{42}\n"
manifest = b"""module ProjectFile
import Project (Project, Targets, test, source, build, manifest)
export main
fn main() -> Text {
    let app = test("check", "A.main", source("a.rs.wvl"), "42");
    manifest(Project("", "", build(app)))
}
"""
# Inject edits at deterministic boundaries in addition to concurrent CLI runs.
hook = r"""
const fs = require("node:fs"), path = require("node:path")
const target = path.resolve("a.rs.wvl")
const read = fs.readFileSync, chmod = fs.chmodSync
let fired = false
function intervene(event) {
  if (!fired && process.env.INTERVENE === event) {
    fired = true
    fs.writeFileSync("fired", event)
    if (process.env.LINK) {
      fs.unlinkSync(target)
      fs.symlinkSync(path.resolve("replacement"), target)
    } else {
      fs.writeFileSync(target, read("replacement"))
    }
  }
}
fs.readFileSync = function(name, ...args) {
  const bytes = read(name, ...args)
  if (typeof name === "string" && path.resolve(name) === target)
    intervene("header")
  return bytes
}
fs.chmodSync = function(name, ...args) {
  chmod(name, ...args)
  if (path.basename(name).startsWith(".wvl-")) intervene("prepared")
}
"""


def invoke(*args, **extra):
    return subprocess.run([wvl, *args], cwd=root, env=dict(env, **extra),
                          text=True, capture_output=True, timeout=15)


def check_sources():
    file = root / "a.rs.wvl"
    project = root / "wavelet.rs.wvl"
    # Read a dependency through normal import resolution, not an explicit path.
    dependency = source.replace(b"main", b"value")
    entry = root / "b.rs.wvl"
    entry.write_bytes(b"module B\nimport A (value)\nexport main\n"
                      b"fn main()->Int { value() }\n")
    file.write_bytes(dependency)
    (root / "inject.cjs").write_text(hook)
    canonical = invoke("format", "--stdout", file).stdout.encode()
    assert canonical != dependency and b"42" in canonical
    for event in ("header", "prepared"):
        for replacement, link in [
            (canonical, ""), (canonical.replace(b"42", b"99"), ""),
            (canonical + b" ", ""), (canonical, "symlink")
        ]:
            file.unlink()
            file.write_bytes(dependency)
            (root / "replacement").write_bytes(replacement)
            result = invoke("run", entry.name, NODE_OPTIONS="--require=./inject.cjs",
                            INTERVENE=event, LINK=link)
            assert (root / "fired").read_text() == event
            (root / "fired").unlink()
            assert file.read_bytes() == replacement
            assert file.is_symlink() == bool(link)
            if replacement == canonical and not link:
                assert result.returncode == 0 and result.stdout == "42\n", result
            else:
                assert result.returncode and not result.stdout, result
            assert not list(root.glob(".wvl-*"))
    file.unlink()
    entry.unlink()
    file.write_bytes(source)
    canonical = invoke("format", "--stdout", file).stdout.encode()
    for _ in range(3):
        file.write_bytes(source)
        project.write_bytes(manifest)
        with ThreadPoolExecutor(4) as pool:
            results = list(pool.map(lambda _: invoke("project", ".", "check"),
                                    range(4)))
        for result in results:
            assert result.returncode == 0 and result.stdout == "42\n", result
        assert file.read_bytes() == canonical
        assert project.read_bytes() != manifest
        assert invoke("format", "--check", ".").returncode == 0
    print("Identical peer, unrelated edit, symlink and parallel projects passed")


def check_browser():
    (root / "site.html").write_text("<body>Wavelet page</body>")
    browser = root / "browser"
    command = ["test-page", "site.html", "--offline", "--expect", "Wavelet page"]
    for script, mode, marker in [
        ("echo 'startup sentinel' >&2; exit 17", 0o700, "startup sentinel"),
        ("exit 3", 0o700, "browser exited"),
        ("echo 'cannot run'", 0o600, "EACCES"),
        ("yes noise | head -n 24000 >&2; echo last >&2; exit 3", 0o700, "last"),
        ("echo 'broken pipe' >&2; exec 3<&- 4>&-; exec sleep 25", 0o700,
         "broken pipe"),
    ]:
        browser.write_text("#!/bin/sh\n" + script + "\n")
        browser.chmod(mode)
        p = invoke(*command, WVL_CHROME=str(browser))
        assert p.returncode == 1 and not p.stdout, p
        assert p.stderr.startswith("Wavelet: browser ") and marker in p.stderr, p
        assert len(p.stderr) <= 3500 and "node:events" not in p.stderr, p
        assert not list(root.glob("wavelet-test-*"))
    missing = invoke(*command, WVL_CHROME=str(root / "missing"))
    assert missing.returncode == 1 and "ENOENT" in missing.stderr, missing
    # Keep the production timeout for Chrome. Compress only this fake CDP
    # deadline, leaving child teardown and delayed stderr handling intact.
    (root / "deadline.cjs").write_text("""
const delay = global.setTimeout
global.setTimeout = (f, ms, ...args) =>
    delay(f, ms === 30000 ? 500 : ms, ...args)
""")
    browser.write_text("#!/bin/sh\necho 'stalled browser' >&2\nexec sleep 60\n")
    late = invoke(*command, WVL_CHROME=str(browser),
                  NODE_OPTIONS="--require=./deadline.cjs")
    assert late.returncode == 1 and "stalled browser" in late.stderr, late
    assert "timeout Target.createTarget" in late.stderr, late
    assert not list(root.glob("wavelet-test-*"))
    success = invoke(*command)
    assert success.returncode == 0 and json.loads(success.stdout)["ok"], success
    print("Startup, exit, permissions, bounded stderr, pipe, timeout and Chrome passed")


with tempfile.TemporaryDirectory() as work:
    root = Path(work).resolve()
    env = dict(os.environ, WVL_REFERENCE=str(root / "disabled"),
               WVL_STDLIB=str(stdlib), TMPDIR=str(root))
    check_sources()
    check_browser()
