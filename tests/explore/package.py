"""Qualify a local Explore candidate without installing the compiler globally."""
from pathlib import Path
import json
import os
import re
import selectors
import shutil
import subprocess
import sys
import tempfile
from urllib.request import Request, build_opener, ProxyHandler
from urllib.error import HTTPError

repo = Path(__file__).resolve().parents[2]
src = Path(os.environ.get("WVL_EXPLORE", repo / "lessons/explore")).resolve()
if not (src / "package.json").is_file():
    sys.exit("Set WVL_EXPLORE to the separate Explore package source directory")
wvl = Path(shutil.which(sys.argv[1])).resolve()


def check(ok, message):
    if not ok:
        raise SystemExit(message)


with tempfile.TemporaryDirectory() as folder:
    root = Path(folder)
    lessons = root / "lessons"
    project = lessons / "explore"
    # Baseline build inputs. Do not rely on stale dist/ or build/ outputs.
    for name in ("explore", "contention"):
        shutil.copytree(src.parent / name, lessons / name,
                        ignore=shutil.ignore_patterns(
                            "node_modules", "build", "dist", ".git"))
    for rel in ("stdlib/resources", "tests/resources/pool"):
        shutil.copytree(repo / rel, root / rel)
    env = dict(os.environ, WVL=str(wvl), WVL_STDLIB=str(repo / "stdlib"),
               WVL_REFERENCE=str(root / "disabled"))
    for args in (["run", "build"], ["test"], ["pack", "--ignore-scripts"]):
        subprocess.run(["npm", *args], cwd=project, env=env, check=True,
                       timeout=180)
    archive, = project.glob("*.tgz")
    consumer = root / "clean"
    consumer.mkdir()
    (consumer / "package.json").write_text('{"private":true}')
    subprocess.run(["npm", "install", "--ignore-scripts", "--offline",
                    "--no-audit", "--no-fund", archive], cwd=consumer,
                   timeout=60, check=True)
    modules = consumer / "node_modules"
    name = "@goforgedev/wavelet-explore"
    pkg = json.loads((modules / name / "package.json").read_text())
    check(pkg["name"] == name, "wrong package")
    for key in ("dependencies", "peerDependencies", "optionalDependencies",
                "bundledDependencies", "bundleDependencies"):
        check(not pkg.get(key), f"runtime dependency in {key}")
    check(set(pkg["bin"]) == {"wvl-explore"}, "unexpected executable")
    check(not (modules / "@goforgedev/wavelet").exists(), "compiler installed")
    # The executable can see node alone, without Python, npm, wvl or lawspec.
    only = consumer / "bin"
    only.mkdir()
    (only / "node").symlink_to(shutil.which("node"))
    child = subprocess.Popen([modules / ".bin/wvl-explore", "--serve",
                              "--port", "0"], cwd=consumer,
                             env={"PATH": str(only), "HOME": str(consumer)},
                             stdout=subprocess.PIPE, text=True)
    try:
        with selectors.DefaultSelector() as ready:
            ready.register(child.stdout, selectors.EVENT_READ)
            check(ready.select(12), "server did not start")
            url = child.stdout.readline().strip()
        check(re.fullmatch(r"http://127\.0\.0\.1:[1-9][0-9]*/", url), url)
        http = build_opener(ProxyHandler({}))
        for path, mime in (("", "text/html"), ("logo", "text/html"),
                           ("contention", "text/html"),
                           ("course.mjs", "text/javascript"),
                           ("logo.mjs", "text/javascript")):
            for method in ("GET", "HEAD"):
                with http.open(Request(url+path, method=method), timeout=5) as r:
                    check(r.status == 200 and r.headers.get_content_type() == mime,
                          f"wrong status or MIME for {path}")
                    size = len(r.read())
                    check(size > 100 if method == "GET" else size == 0, path)
        for path, method, expected in (("package.json", "GET", 404),
                                       ("", "POST", 405)):
            try:
                http.open(Request(url+path, method=method), timeout=5)
            except HTTPError as error:
                check(error.code == expected, str(error.code))
                error.close()
            else:
                sys.exit("unexpectedly served " + method + " " + path)
        if os.environ.get("WVL_PLAYWRIGHT"):
            test = repo / "tests/explore/browser.cjs"
            module = modules / name / "build/course.mjs"
            subprocess.run(["node", test, url, module], check=True, timeout=300)
        print("Explore", pkg["version"], archive.stat().st_size,
              "bytes, isolated npm install and loopback checks passed")
    finally:
        child.terminate()
        try:
            child.wait(timeout=5)
        except subprocess.TimeoutExpired:
            child.kill()
            child.wait()
