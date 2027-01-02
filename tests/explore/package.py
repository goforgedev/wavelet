"""Qualify a local Explore candidate without installing the compiler globally."""
from pathlib import Path
import json
import os
import re
import selectors
import shutil
import signal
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
    for rel in ("stdlib", "tests/resources/pool"):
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
    command = modules / ".bin/wvl-explore"
    marker = consumer / "launch.txt"
    launcher = consumer / "launch"
    launcher.write_text('#!/bin/sh\nprintf "%s" "$1" > "$HOME/launch.txt"\n')
    launcher.chmod(0o755)
    isolated = {"PATH": str(only), "HOME": str(consumer),
                "WVL_BROWSER": str(launcher)}

    def invoke(*args, status, message):
        result = subprocess.run([command, *args], cwd=consumer, env=isolated,
                                capture_output=True, text=True, timeout=10)
        check(result.returncode == status and
              message in result.stdout + result.stderr,
              (args, result.returncode, result.stdout, result.stderr))

    invoke("--help", status=0, message="wvl-explore")
    for args in [("--no",), ("--port",), ("--port", "-1"), ("--port", "65536"),
                 ("--port", "42a"), ("--port", "")]:
        invoke(*args, status=2, message="wvl-explore")

    def start(port, *flags, browser=launcher):
        return subprocess.Popen([command, "--serve", "--port", port, *flags],
                                cwd=consumer, env=dict(isolated, WVL_BROWSER=str(browser)),
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)

    child = start("0")
    try:
        with selectors.DefaultSelector() as ready:
            ready.register(child.stdout, selectors.EVENT_READ)
            check(ready.select(12), "server did not start")
            url = child.stdout.readline().strip()
        check(re.fullmatch(r"http://127\.0\.0\.1:[1-9][0-9]*/", url), url)
        port = url.split(":")[-1].strip("/")
        invoke("--port", port, status=1, message="Port in use")
        check(not marker.exists(), "browser opened without --open")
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
        subprocess.run(["node", repo / "tests/node/site/live.mjs",
                        modules / name / "build/app.mjs"], check=True, timeout=30)
        if os.environ.get("WVL_PLAYWRIGHT"):
            test = repo / "tests/explore/browser.cjs"
            module = modules / name / "build/course.mjs"
            subprocess.run(["node", test, url, module], check=True, timeout=300)

    finally:
        child.terminate()
        try:
            child.wait(timeout=5)
        except subprocess.TimeoutExpired:
            child.kill()
            child.wait()

    check(child.returncode == 0, "unclean SIGTERM")
    for executable in [launcher, consumer / 'unavailable']:
        child = start(port, "--open", browser=executable)
        try:
            with selectors.DefaultSelector() as ready:
                ready.register(child.stdout, selectors.EVENT_READ)
                check(ready.select(12), "listener did not reopen")
                check(child.stdout.readline().strip() == url, "wrong origin")
            if executable == launcher:
                check(marker.read_text() == url, "unexpected launch")
                marker.unlink()
            else:
                check(not marker.exists(), "unexpected fallback")
            child.send_signal(signal.SIGINT)
            _, stderr = child.communicate(timeout=5)
            check(child.returncode == 0, "unclean SIGINT")
            if executable != launcher:
                check("Open the link manually" in stderr, "missing launch warning")
        finally:
            if child.poll() is None:
                child.kill()
                child.wait()
    if os.environ.get("WVL_EXPLORE_ARCHIVE"):
        output = Path(os.environ["WVL_EXPLORE_ARCHIVE"])
        with output.open("xb") as f:
            f.write(archive.read_bytes())
    print("Explore", pkg["version"], archive.stat().st_size,
          "bytes, clean install, CLI, loopback, launch and rebind passed")
