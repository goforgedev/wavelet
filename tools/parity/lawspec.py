"""Probe structural conversion against an isolated standalone git revision."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory


def check_units(wvl, root, entries, results):
    # Only this pinned generator input is outside the unit grammar. Its
    # expanded fixture must pass the same conversion as every other unit.
    directive = 'templates/test/fixtures/eq-set-operations-library.lawspec'
    expanded = directive.removeprefix('templates/')
    expected = b'//@ eq-set-operations-source\n'
    if (root / directive).read_bytes() != expected:
        raise SystemExit("Generator fixture changed, review its classification")
    banner = '-- Generated from ' + directive + ' by lawspec-dev generate.'
    if not (root / expanded).read_text().startswith(banner):
        raise SystemExit("The generated fixture lost its provenance")
    with TemporaryDirectory() as folder:
        out = Path(folder) / 'converted'
        rejected = subprocess.run(
            [wvl, "spec", "convert", directive, "--to", "py", "-o", out],
            cwd=root, capture_output=True)
        if (rejected.returncode != 1 or out.exists() or
                b'expected a named unit' not in rejected.stderr + rejected.stdout):
            raise SystemExit("Generator input was accepted or failed unexpectedly")
    failed = {name for name, code in results.items() if code != '0'}
    if failed != {directive}:
        raise SystemExit('Unexpected conversion results: ' +
                         ', '.join(sorted(failed ^ {directive})))
    print(f"{len(entries)-1} unit paths, expanded fixture accepted, "
          "generator directive rejected without writes", file=sys.stderr)


def roundtrip(wvl, root, entries, results, jobs):
    views = 'canonical py rs ml ex lisp logo law java'.split()
    with TemporaryDirectory() as folder:
        work = Path(folder)
        src = work / 'src'
        src.mkdir()
        unique = {}
        for name, obj in entries.items():
            if results[name] == '0' and obj not in unique:
                unique[obj] = name
                (src / (obj + '.lawspec')).write_bytes((root / name).read_bytes())
        if not unique:
            raise SystemExit("No inputs for round-trip comparison")

        def convert(source, dest, view):
            subprocess.run([wvl, 'spec', 'convert', source, '--to', view,
                            '-o', dest], check=True, cwd=work,
                           stdout=subprocess.DEVNULL, timeout=600)
            suffix = ('' if view == 'canonical' else '.' + view) + '.lawspec'
            expected = {obj + suffix for obj in unique}
            if {f.name for f in dest.iterdir()} != expected:
                raise SystemExit(f"Incomplete output in {dest}")

        canonical = work / 'original'
        convert(src, canonical, 'canonical')

        def verify(view):
            rendered, back = work / view, work / ('back-' + view)
            convert(src, rendered, view)
            convert(rendered, back, 'canonical')
            for obj, name in unique.items():
                file = obj + '.lawspec'
                if (canonical/file).read_bytes() != (back/file).read_bytes():
                    raise SystemExit(f"{name} changed after {view} round trip")
            print(f"{view}: {len(unique)} byte-identical canonical returns",
                  file=sys.stderr)

        with ThreadPoolExecutor(max_workers=jobs) as pool:
            list(pool.map(verify, views))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("checkout", type=Path)
    parser.add_argument("compiler")
    parser.add_argument("--revision", default="7f8df8192dd8368255819eddd1c7530644c8160b")
    parser.add_argument("--baseline", type=Path,
                        help="reject a regression from an earlier TSV")
    parser.add_argument("--jobs", type=int, default=2)
    parser.add_argument("--require-units", action="store_true",
                        help="require every unit and reject the generator directive")
    parser.add_argument("--roundtrip", action="store_true",
                        help="compare all nine projections of accepted inputs")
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
        if args.require_units:
            check_units(wvl, root, entries, results)
        if args.roundtrip:
            roundtrip(wvl, root, entries, results, args.jobs)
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
