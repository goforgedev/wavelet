"""Bind the combined feature review to repository evidence and DAG tasks."""
import argparse
from collections import Counter
import csv
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DOC = ROOT / "docs/roadmap/reference"
LANGS = dict(blood="BloodLang", rattle="Rattle", idris="Idris 2", lean="Lean 4",
             unison="Unison", erlang="Erlang/OTP", elixir="Elixir",
             wing="Wing", go="Go", xgo="Go+/XGo")


def source_table(rows, pins, families):
    counts = Counter((language, kind) for language, kind, name in rows)
    kinds = ("language", "library", "method")
    if {key[1] for key in counts} != set(kinds):
        raise ValueError("inventory source kinds changed")
    table = [
        "## Scope by reference",
        "",
        "Follow each link to the source revision. The first three counts",
        "describe entries in the inventory. Different repositories organize",
        "their documentation and libraries differently. The final count",
        "shows how many shared feature families cite that reference. A",
        "family can cite several languages. None of these counts measures",
        "implementation completeness.",
        "",
        "| Pinned reference | Language entries | Library entries | Methods | Families |",
        "| --- | ---: | ---: | ---: | ---: |",
    ]
    for key, label in LANGS.items():
        repo, sha = pins[key]
        link = f"[{label}](https://github.com/{repo}/tree/{sha})"
        entries = [f"{counts[key, kind]:,}" for kind in kinds]
        n = sum(key in row["references"].split() for row in families)
        table.append("| " + " | ".join([link, *entries, str(n)]) + " |")
    return table + ["", "## Combined behavior and acceptance criteria", ""]


def review():
    pins = json.loads((DOC / "pins.json").read_text())
    assert set(pins) == set(LANGS)
    with (DOC / "inventory.tsv").open() as stream:
        inventory = list(csv.DictReader(stream, delimiter="\t"))
    rows = [(r["language"], r["kind"], r["name"]) for r in inventory]
    if len(set(rows)) != len(rows):
        raise ValueError("duplicate inventory entry")
    graph = json.loads((DOC.parent / "frontier.json").read_text())
    keys = {t["key"]: t["done"] for t in graph}
    with (DOC / "families.tsv").open() as stream:
        families = list(csv.DictReader(stream, delimiter="\t"))
    by_name = {r["family"]: r for r in families}
    if len(by_name) != len(families):
        raise ValueError("duplicate family")
    links = set()
    output = [
        "# Combined feature review",
        "",
        "The columns distinguish influences, tested Wavelet behavior and the",
        "next missing contract. Sources identify relevant comparisons. A row",
        "does not assert that every named language has identical semantics.",
        "A passing test covers only the named surface. Every family stays open",
        "until its remaining contract has separate evidence.",
        "",
        "The [inventory](inventory.tsv) retains all " + f"{len(rows):,}" +
        " source entries for review.",
        "Each entry depends on its pinned source revision. The inventory is",
        "broader than this list of shared behaviors. An unexamined entry gets",
        "no implementation credit. See [source scope](README.md) and",
        "[the full dependency graph](../frontier.json).",
        "",
        *source_table(rows, pins, families),
        "Each row depends on the named tasks. A check mark means the",
        "prerequisite has evidence for its stated scope. A circle means the",
        "prerequisite remains open. Regenerate with",
        "`python3 tools/parity/features.py --write`.",
        "",
        "| Feature | Reference languages | Dependencies | Wavelet evidence | Remaining acceptance test |",
        "| --- | --- | --- | --- | --- |",
    ]
    for row in families:
        refs = row["references"].split()
        deps = row["needs"].split()
        if not (refs and deps and all(row.values())):
            raise ValueError(row)
        if len(refs) != len(set(refs)) or len(deps) != len(set(deps)):
            raise ValueError(row)
        links.update(refs)
        label = ", ".join(LANGS[key] for key in refs)
        needs = ", ".join(("✓ " if keys[k] else "○ ") + k for k in deps)
        evidence = row["evidence"]
        path = row["path"]
        if path != "-":
            target = ROOT / path
            if not target.is_file() or not target.resolve().is_relative_to(ROOT):
                raise ValueError(path)
            evidence = f"[{evidence}](../../../{path})"
        elif evidence != "Open":
            raise ValueError("missing evidence path")
        fields = [row["family"], label, needs, evidence, row["acceptance"]]
        if any("|" in cell for cell in fields):
            raise ValueError(row)
        output.append("| " + " | ".join(fields) + " |")
    assert links == set(LANGS) == {r[0] for r in rows}
    return "\n".join(output) + "\n", len(families), len(rows)


def validate(write=False):
    rendered, families, sources = review()
    path = DOC / "features.md"
    if write:
        path.write_text(rendered)
    elif rendered != path.read_text():
        raise ValueError("feature review stale. Run tools/parity/features.py --write")
    return f"{families} open feature families, {sources} indexed source entries"


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true")
    print(validate(parser.parse_args().write))
