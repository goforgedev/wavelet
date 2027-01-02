#!/usr/bin/env bash
set -euo pipefail
v=$(command -v "${1:-wvl}")
case "$v" in /*) ;; *) v=$PWD/$v;; esac
cd "$(dirname "$0")/../.."
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
# Check inherited runtime and primitive ABI independently of generated code.
node tools/host/bootstrap.cjs inspect "$v"
node - "$v" "$d" <<'JS'
const fs = require('node:fs')
const text = fs.readFileSync(process.argv[2], 'utf8')
const changes = {
  runtime: s => s.replace('MIT License', 'changed'),
  primitive: s => s.replace('const SEED={', 'const SEED={ '),
  transport: s => s.replace('function transport(args) {',
                             'function transport(args) { /* changed */'),
  suffix: s => s + '\nprocess.exit(0);\n',
  boundary: s => s + '\n// WAVELET-END\n'
}
for (const [name, change] of Object.entries(changes))
  fs.writeFileSync(process.argv[3]+'/'+name,change(text),{flag:'wx'})
JS
for part in runtime primitive boundary transport suffix; do
    if node tools/host/bootstrap.cjs inspect "$d/$part" >"$d/log" 2>&1; then
        echo "Accepted changed $part" >&2
        exit 1
    fi
    grep -Eq 'prefix changed|primitive ABI changed|host transport changed|expected one generated' "$d/log"
done
# A different compiler may claim the expected version. It must never run.
cat > "$d/seed" <<'BAD'
#!/bin/sh
touch "$WVL_BOOTSTRAP_MARKER"
echo 'Wavelet 0.25.0-beta.12'
BAD
chmod +x "$d/seed"
export WVL_BOOTSTRAP_MARKER=$d/ran
for version in 12 15; do
    if bash tools/convert/from-beta"$version".sh "$d/seed" "$d/bad" >"$d/log" 2>&1; then
        exit 1
    fi
    grep -Fq 'expected the published @goforgedev/wavelet' "$d/log"
    test ! -e "$d/ran"
    test ! -e "$d/bad"
done
echo 'Seed and inherited runtime checks passed'
