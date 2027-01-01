"""Probe structural conversion against an isolated standalone git revision."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("checkout", type=Path)
    parser.add_argument("compiler")
    parser.add_argument("--revision", default="7f8df8192dd8368255819eddd1c7530644c8160b")
    parser.add_argument("--baseline", type=Path,
                        help="reject a regression from an earlier TSV")
    parser.add_argument("--jobs", type=int, default=2)
    args = parser.parse_args()
    tool = shutil.which(args.compiler)
    if not tool:
        parser.error("missing Wavelet command")
    wvl = Path(tool).absolute()

    def git(*cmd):
        return subprocess.check_output(["git", "-C", args.checkout, *cmd])

    rev = git("rev-parse", "--verify", args.revision + "^{commit}").decode().strip()
    records = git("ls-tree", "-rz", rev).split(b"\0")
    entries = {}
    for record in records:
        if record.endswith(b".lawspec"):
            meta, raw = record.split(b"\t", 1)
            mode, kind, obj = meta.decode().split()
            path = Path(raw.decode())
            if (kind != "blob" or mode not in ("100644", "100755")
                    or path.is_absolute() or ".." in path.parts):
                raise ValueError(record)
            entries[str(path)] = obj
    if not entries:
        parser.error("no .lawspec files")
    prior = {}
    if args.baseline:
        for line in args.baseline.read_text().splitlines():
            name, status, *_ = line.split("\t")
            prior[name] = status
        if prior.keys() != entries.keys():
            parser.error("different source sets")

    with TemporaryDirectory() as folder:
        root = Path(folder)
        blobs = {}
        for name, obj in entries.items():
            if obj not in blobs:
                blobs[obj] = git("cat-file", "blob", obj)
            path = root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(blobs[obj])

        def run(name):
            result = subprocess.run(
                [wvl, "spec", "convert", name, "--to", "py", "--check"],
                cwd=root, timeout=60, capture_output=True)
            if result.returncode not in (0, 1, 2):
                raise RuntimeError((name, result.returncode, result.stderr))
            return name, str(result.returncode)

        with ThreadPoolExecutor(max_workers=args.jobs) as pool:
            results = dict(pool.map(run, entries))
        if {p for p in root.rglob("*") if p.is_file()} != {root / f for f in entries}:
            raise RuntimeError("check modified the tree")
        for name, obj in entries.items():
            if (root / name).read_bytes() != blobs[obj]:
                raise RuntimeError("check rewrote " + name)
            print(name, results[name], obj, sep="\t")
        passed = [f for f, status in results.items() if status == "0"]
        distinct = {entries[f] for f in passed}
        lost = sorted(f for f in prior if prior[f] == "0" and f not in passed)
        print(f"{rev}  {len(passed)}/{len(entries)} paths  "
              f"{len(distinct)}/{len(blobs)} distinct inputs", file=sys.stderr)
        if lost:
            raise SystemExit("Lost successful conversions: " + ", ".join(lost))


if __name__ == "__main__":
    main()
