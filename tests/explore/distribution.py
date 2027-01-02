"""Check the actual compiler, companion and ZIP without extracting anything."""
import json
from pathlib import Path, PurePosixPath
import sys
import tarfile
import zipfile


def inspect(names):
    for name in names:
        parts = PurePosixPath(name).parts
        if any(parts[i:i+2] in (("lessons", "explore"),
                                ("lessons", "contention"))
               for i in range(len(parts)-1)):
            raise ValueError("teaching app in tool distribution: " + name)
        if "wvl-explore" in parts or "wavelet-explore" in parts:
            raise ValueError("Explore dependency: " + name)


def check(folder):
    archives = list(folder.glob("*.tgz"))
    if len(archives) != 2:
        raise ValueError("expected both GoForge npm archives")
    wanted = {"@goforgedev/wavelet", "@goforgedev/lawspec"}
    for path in archives:
        with tarfile.open(path, "r:gz") as pack:
            names = pack.getnames()
            inspect(names)
            meta = json.load(pack.extractfile("package/package.json"))
            wanted.remove(meta["name"])
            if "wavelet-explore" in json.dumps(meta):
                raise ValueError("Explore in package metadata")
            if meta["name"] == "@goforgedev/wavelet":
                if "package/source/lessons/examples/flower.logo.wvl" not in names:
                    raise ValueError("compiler lost the Logo example")
            print(meta["name"], meta["version"], len(names), "entries checked")
    kit, = folder.glob("*.zip")
    with zipfile.ZipFile(kit) as bundle:
        names = bundle.namelist()
        inspect(names)
        if not any(n.endswith("/source/lessons/examples/flower.logo.wvl")
                   for n in names):
            raise ValueError("ZIP lost the Logo example")
        print(kit.name, len(names), "entries checked")


if __name__ == "__main__":
    for name in ("package/source/lessons/explore/site/turtle.html",
                 "kit/source/lessons/contention/page.html",
                 "package/node_modules/@goforgedev/wavelet-explore/package.json"):
        try:
            inspect([name])
        except ValueError:
            continue
        sys.exit("accepted forbidden entry: " + name)
    check(Path(sys.argv[1]))
