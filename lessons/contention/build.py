"""Build a self-contained page from the lesson and two isolated pool builds."""

from base64 import b64encode
from html import escape
from pathlib import Path
import re
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory


here = Path(__file__).resolve().parent
root = here.parents[1]
wvl = sys.argv[1] if len(sys.argv) > 1 else "wvl"
if "/" in wvl:
    wvl = str(Path(wvl).absolute())


def compile_page(work):
    def run(*args):
        subprocess.run([wvl, *args], cwd=work, check=True)

    # Build only copies because running Wavelet may also format its inputs.
    for source in (
        root / "stdlib/resources/pool_protocol.rs.wvl",
        root / "stdlib/resources/pool.rs.wvl",
        root / "tests/resources/pool/bindings.rs.wvl",
        here / "contention.py.wvl",
        here / "contention.py.lawspec",
        here / "scene.py.wvl",
    ):
        shutil.copyfile(source, work / source.name)

    spec = "contention.py.lawspec"
    app = "contention.py.wvl"
    run("spec", "generate", spec, "--target", "wavelet", "-o", "laws.rs.wvl")
    text = (work / spec).read_text()
    titles = re.findall(r'^  property "([^"]+)":', text, re.M)
    if len(titles) != 3:
        raise ValueError("Update the lesson for the new set of properties")
    page = (here / "page.html").read_text()
    for i, title in enumerate(titles, 1):
        page = page.replace(f"@@LAW{i}@@", escape(title))
    page = page.replace("@@SPEC@@", escape(text))
    page = page.replace("@@APP@@", escape((work / app).read_text()))

    protocol = work / "pool_protocol.rs.wvl"
    original = protocol.read_text()
    guard = "if stamp == generation\n"
    if original.count(guard) != 1:
        raise ValueError("Cannot isolate the generation check")
    for mode, code in (
        ("SAFE", original),
        ("BUG", original.replace(guard, "if stamp > 0\n")),
    ):
        protocol.write_text(code)
        run("web", "Lesson", protocol.name, "pool.rs.wvl", "bindings.rs.wvl",
            "laws.rs.wvl", app, "scene.py.wvl", "-o", f"{mode}.mjs")
        data = b64encode((work / f"{mode}.mjs").read_bytes()).decode("ascii")
        page = page.replace(f"@@{mode}@@", data)
    if "@@" in page:
        raise ValueError("Unfilled page placeholder")
    return page


if __name__ == "__main__":
    dest = here / "build" / "index.html"
    dest.parent.mkdir(exist_ok=True)
    with TemporaryDirectory(dir=dest.parent) as tmp:
        out = Path(tmp) / "index.html"
        out.write_text(compile_page(Path(tmp)))
        out.replace(dest)
    print(dest.as_uri())
