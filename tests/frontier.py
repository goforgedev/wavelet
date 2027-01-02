"""Exercise scheduling separately from release acceptance, including failures."""
import json
import subprocess
import sys
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parents[1]
frontier = root / "tools/frontier.py"
graph = root / "docs/roadmap/frontier.json"
original = graph.read_bytes()
nodes = {t["key"]: t for t in json.loads(original)}


def run(*args, status=0):
    result = subprocess.run([sys.executable, "-B", frontier, *args],
                            text=True, capture_output=True, cwd=root)
    if result.returncode != status:
        raise AssertionError((args, result.returncode, result.stdout, result.stderr))
    return result.stdout


# Preserve every mandatory branch even if a metadata edit drops an edge.
required = set("""cloud1 language1 commonLibrary operational1
    infraLocal infraExport phaseEffects portableResources foreignWorkloads
    infraLifecycle infraAws infraGcp infraAzure lambdaCore principalTypes
    piCore otpElixir leanEvidence idrisQuantities bloodEffects rattleRefinement
    unisonPlacement referenceDisposition
    parallelFormat browserStartup tailLowering tailTargets fieldReplay
    proofExamples indexedCoverage sourceInduction proofFlow
    lawHaskell lawRust lawSwift lawOne
    browserFiles editor httpServer browserLaunch logoRuntime""".split())
assert all(nodes[k].get("release") == "1.0" for k in required)
reachable = {"prodEvidence"}
while True:
    extra = {d for k in reachable for d in nodes[k]["needs"]} - reachable
    if not extra:
        break
    reachable.update(extra)
assert required <= reachable
# The product requirements specify order, not just reachability.
for key, parents in {
    "commonLibrary": {"browserFiles", "editor", "httpServer",
                      "browserLaunch", "logoRuntime"},
    "exploreSource": {"exploreBaseline"},
    "exploreLessons": {"exploreSource", "logoRuntime"},
    "exploreControls": {"exploreSource", "browserFiles", "editor", "frameOwner"},
    "exploreServer": {"exploreSource", "httpServer", "browserLaunch"},
    "exploreLaws": {"exploreLessons", "exploreControls", "exploreServer"},
    "exploreBrowsers": {"exploreLaws"},
    "explorePackage": {"exploreBrowsers"},
    "host": {"parallelFormat", "browserStartup"},
    "tailTargets": {"tailLowering", "hardware"},
    "tailPolicy": {"tailLowering"},
    "sourceInduction": {"indexedCoverage"},
    "language1": {"sourceInduction", "proofFlow", "tailTargets"},
    "law": {"lawHaskell", "lawRust", "lawSwift"},
    "lawOne": {"law"},
    "lawMigration": {"lawOne"},
    "lawRetirement": {"lawMigration"},
    "iosUI": {"iosLibrary"},
    "androidUI": {"androidLibrary"},
}.items():
    assert parents <= set(nodes[key]["needs"]), key
blocked = {k for k in reachable if not nodes[k]["done"]}
report = run("--release", status=int(bool(blocked)))
assert {line.split("\t")[0] for line in report.splitlines() if "\t" in line} == blocked
assert not any(nodes[k]["done"] and not nodes[k].get("evidence") for k in required)
listing = run("--starts")
rows = [line.split("\t") for line in listing.splitlines() if "\t" in line]
assert {key for key, _, _ in rows} == {k for k, v in nodes.items() if not v["done"]}
for key, entry, waiting in rows:
    unmet = sorted(k for k in nodes[key]["needs"] if not nodes[k]["done"])
    assert waiting == (",".join(unmet) or "-")
    assert entry != "-"
assert any(k == "contracts" and s == "atlas" for k, s, w in rows)
run("--start", "unknown", status=2)
run("--start", "contracts", status=2)
run("--start", "host", status=2)
with tempfile.TemporaryDirectory() as tmp:
    private = Path(tmp)
    path = private / "wavelet/parity/audit/start.mjs"
    path.parent.mkdir(parents=True)
    path.write_text("""
import {appendFileSync} from 'node:fs'
appendFileSync('started',JSON.stringify(process.argv.slice(2))+'\\n')
if (process.argv.includes('graph')) process.exitCode = 1
""")
    args = ["--atlas", tmp, "--start"]
    run(*args, "contracts", "nonexistent", status=2)
    run(*args, "contracts", "host", status=2)
    assert not (private / "started").exists()
    run(*args, "contracts", "contracts", "wire")
    run(*args, "graph", status=1)
    assert (private / "started").read_text().splitlines() == [
        '["contracts","wire"]', '["graph"]']
assert graph.read_bytes() == original
print("Frontier dependencies, preflight, selection, failure and immutability passed")
