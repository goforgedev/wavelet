"""Compile the actual site routes and reject crossed or repeated owners."""
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory

root = Path(__file__).resolve().parents[3]
wvl = Path(shutil.which(sys.argv[1])).resolve()
app = root / "lessons/explore"
node = root / "stdlib/node"
here = Path(__file__).resolve().parent
with TemporaryDirectory() as directory:
    tmp = Path(directory)
    env = dict(os.environ, WVL_STDLIB=str(root/"stdlib"),
               WVL_REFERENCE=str(tmp/"none"))

    def run(*args, reject=None):
        p = subprocess.run([wvl, *args], cwd=tmp, env=env, text=True,
                           capture_output=True, timeout=90)
        out = p.stdout + p.stderr
        if reject is None:
            assert p.returncode == 0, out
        else:
            assert p.returncode == 1 and reject in out, out
        return out

    for src in (node/"http_lifetime.rs.wvl", node/"http_server.rs.wvl",
                here/"bindings.rs.wvl", app/"routes.rs.wvl",
                app/"specifications/server.py.lawspec"):
        shutil.copy(src, tmp)
    spec = "server.py.lawspec"
    run("spec", "fmt", "--check", spec)
    args = ("spec", "test", spec, "--bindings", "bindings.rs.wvl",
            "--bindings", "routes.rs.wvl", "--bindings", "http_server.rs.wvl",
            "--engine", "standalone", "--target", "js", "--count", "512",
            "--seed", "42")
    print(run(*args).strip())
    path = tmp/"routes.rs.wvl"
    source = path.read_text()
    assert 'Html()' in source
    path.write_text(source.replace('Html()', 'JavaScript()'))
    print(run(*args, reject="failed law The lesson and module").strip())
    path.write_text(source)
    life = "http_lifetime.rs.wvl"
    imports = """module Invalid
import HttpLifetime (
    bound, accepted, started, shutdown, disconnect, complete, interrupt
)
export main
fn main() -> Int {
"""
    for init, finish, reason in [
        ("bound(1)", "shutdown(owner) + shutdown(owner)", "linear"),
        ("accepted(2)", "disconnect(owner) + disconnect(owner)", "linear"),
        ("started(3)", "complete(owner) + interrupt(owner)", "linear"),
        ("started(4)", "42", "unconsumed"),
        ("bound(5)", "disconnect(owner)", "expected"),
    ]:
        bad = tmp/"bad.rs.wvl"
        bad.write_text(imports+"let owner = "+init+";\n"+finish+"\n}\n")
        run("web", "Invalid", life, bad, "-o", "bad.mjs", reject=reason)
        assert not (tmp/"bad.mjs").exists()
    broken = source.replace('let verb = Request_method(req);',
                            'let lost = plain(reply, 200, "");\n'
                            '    let verb = Request_method(req);')
    assert broken != source
    path.write_text(broken)
    run("web", "ExploreRoutes", "http_server.rs.wvl", path, "-o", "bad.mjs",
        reject="linear")
    assert not (tmp/"bad.mjs").exists()
    print("Six lifetime, cross-handle and duplicate-send mutants rejected")
