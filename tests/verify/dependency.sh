#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
sources=(compiler/verify/{contracts,depends,replay}.rs.wvl
    tests/verify/dependency.rs.wvl)
smt=compiler/verify/smt.rs.wvl
"$wvl" web DependencyCheck "$smt" "${sources[@]}" -o "$tmp/test.mjs"
# Reject a change to the shipped helper while compiling the real consumer.
sed 's/Words_get(b, i)), b, i + 1/Words_get(b, i)), b, i + 2/' "$smt" \
    > "$tmp/skip.rs.wvl"
if "$wvl" web DependencyCheck "$tmp/skip.rs.wvl" "${sources[@]}" \
        -o "$tmp/skip.mjs" > "$tmp/log" 2>&1; then
    echo 'Skipped input unexpectedly passed proof checking' >&2
    exit 1
fi
test ! -e "$tmp/skip.mjs"
grep -Fq 'unsupported proof fragment' "$tmp/log" || { cat "$tmp/log"; exit 1; }
cd "$tmp"
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {query, facts, checked} from './test.mjs'
const solver = execFileSync('z3', ['-version'], {encoding:'utf8'}).trim()
assert.equal(solver, 'Z3 version 5.1.0 - 64 bit')
const run = input => execFileSync('z3', ['-in'], {
    input, encoding:'utf8', timeout:10000
}).trim()
const positive = '(>= x0 0)', negative = '(< x0 0)'
const paths = [[positive,positive],[positive,negative],[negative,negative]]
for (const cursor of [true,false]) {
    const answers = paths.map(([left,right], i) => {
        const expected = [left, '(let ((x0 x2) (x1 x3)) '+right+')', '(= x1 x3)']
        if (cursor) expected.push('(= x0 x2)')
        assert.deepEqual(facts(cursor,BigInt(i)), expected)
        const input = query(cursor,BigInt(i))
        const answer = run(input)
        assert.equal(answer, cursor ? 'unsat' : 'sat')
        return answer
    })
    assert.equal(checked(solver,cursor,...answers), cursor)
    assert.equal(checked('wrong solver',cursor,...answers), false)
}
assert.equal(checked(solver,true,'unsat','unknown','unsat'),false)
// Replay a concrete mixed-exit counterexample. The offsets match, but
// the absolute cursor positions are 1 and 2.
const example = '(assert (= x0 1))\n(assert (= x2 (- 2)))\n'
const replay = cursor => run(query(cursor,1n).replace(
    '(check-sat)', example+'(check-sat)'))
assert.equal(replay(false), 'sat')
assert.equal(replay(true), 'unsat')
JS
echo 'Checked SMT.combine through three true and three false dependency queries'
