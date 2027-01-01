#!/usr/bin/env bash
# Use the same declared layout to drive all five host generators. The
# individual runner tests exercise actual implementation calls and replay.
set -euo pipefail
wvl=$1
root=$(cd "$(dirname "$0")/../../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
cp "$root/tests/property/direct/bounds.lawspec" .
# Reject a wrong width even on a field unused by the comparison.
sed 's/y :: Int32/y :: Int64/' bounds.lawspec > wrong.lawspec
# 16 Point instances fit the 32-draw limit. One more leaf exceeds it.
for unit in fits exceeds; do
    awk -v name="$unit" '/depth ::/ {
        for (i=0; i<14; ++i) print "  extra" i " :: Point"
        if (name == "fits") next
    }
    {print}' bounds.lawspec > "$unit.lawspec"
    "$wvl" spec check "$unit.lawspec"
done
for target in java go clr python rust; do
    case $target in
        java) ext=java ;;
        go) ext=go ;;
        clr) ext=cs ;;
        python) ext=py ;;
        rust) ext=rs ;;
    esac
    # Never compile the placeholder. Generation inspects the typed
    # specification before the host compiler checks a real implementation.
    touch "Adapter.$ext"
    project() {
        "$wvl" spec hegel "$1.lawspec" --target "$target" \
            --bindings "Adapter.$ext" -o "$2"
    }
    project bounds "$target"
    project fits "$target-max"
    for unit in wrong exceeds; do
        if project "$unit" refused >log 2>&1; then exit 1; fi
        grep -Fq 'Int32 record' log
        test ! -e refused
    done
done
python3 - <<'PY'
import json
from pathlib import Path

reports = sorted(Path('.').glob('*/laws.json'))
assert len(reports) == 10
for path in reports:
    labels = ['first', 'last']
    maximum = path.parent.name.endswith('-max')
    if maximum:
        labels.extend('extra' + str(i) for i in range(14))
    keys = [label + '.' + field for label in labels for field in ('x', 'y')]
    if not maximum:
        keys.append('depth')
    assert json.loads(path.read_text())['fields'] == keys, path
PY
echo 'Five native layouts, declaration order, width and input limits passed'
