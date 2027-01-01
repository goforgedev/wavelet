#!/usr/bin/env bash
# Two independent signed input intervals larger than the enumeration budget.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
cd "$tmp"
source_file() {
    cat > "$1.rs.wvl" <<WVL
module Plane
export value
fn value(x: Int, y: Int) -> Int
    requires { x >= $2 && x <= $3 }
    requires { y >= $4 && y <= $5 }
    proves { $6 }
{ $7 }
WVL
}
check() {
    "$wvl" verify --entry Plane.value "$1.rs.wvl" | grep -F 'kernel-checked'
    "$wvl" web Plane "$1.rs.wvl" -o "$1.mjs"
}
deny() {
    if "$wvl" web Plane "$1.rs.wvl" -o bad.mjs >log 2>&1; then
        echo "unexpectedly accepted $1" >&2
        exit 1
    fi
    test ! -e bad.mjs
    grep -Fq "$2" log || { cat log; exit 1; }
}

source_file slope -1000000 1000000 -2000000 2000000 \
    'result >= -7000000 && result < 7000001' 'x + y * (-3)'
check slope
min='(-9223372036854775807 - 1)'
max=9223372036854775807
source_file signed "$min" "$max" "$min" "$max" 'result == y' 'x - x + y'
check signed
source_file singleton 0 0 "$min" "$max" 'result == y' 'x + y'
check singleton
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import {value as slope} from './slope.mjs'
import {value as signed} from './signed.mjs'
import {value as single} from './singleton.mjs'
const min = -(1n << 63n), max = -1n - min
for (const x of [min, min + 1n, -1n, 0n, 1n, max - 1n, max]) {
  for (const y of [min, 0n, max]) assert.equal(signed(x, y), y)
  assert.equal(single(0n, x), x)
}
for (const x of [-1000000n, -7n, 0n, 123n, 1000000n]) {
  for (const y of [-2000000n, -57n, 0n, 19n, 2000000n]) assert.equal(slope(x,y), x - 3n*y)
}
assert.throws(() => single(1n, 0n), /requires failed/)
assert.throws(() => slope(0n, -2000001n), /requires failed/)
JS

sed 's/7000001/7000000/' slope.rs.wvl > high.rs.wvl
deny high 'proof failed for x=1000000, y=-2000000'
sed 's/-7000000/-6999999/' slope.rs.wvl > low.rs.wvl
deny low 'proof failed for x=-1000000, y=2000000'
source_file cancel 0 "$max" 1 1 'result == x' 'x + y - y'
deny cancel 'signed overflow for x=9223372036854775807, y=1'
source_file negate "$min" 0 -1 -1 'result >= 0' '-x + (y + 1)'
deny negate 'signed overflow for x=-9223372036854775808, y=-1'
source_file multiply "$min" 0 -1 -1 'result >= 0' 'x * (-1) + y'
deny multiply 'signed overflow for x=-9223372036854775808, y=-1'
source_file post "$min" "$max" 1 1 'result + y - y == x' 'x'
deny post 'signed overflow in proof for x=9223372036854775807, y=1'
source_file empty 0 1000 2 1 'result == x' 'x'
deny empty 'proof requires a nonempty domain'

# These hold at every corner and fail inside. They must fall through
# to enumeration, which is allowed for small domains only.
for claim in 'result != 0' 'result < 0 || result > 0' 'result * result > 0'; do
    source_file curve -100 100 -100 100 "$claim" 'x'
    deny curve 'proof domain exceeds 256 cases'
done
source_file square -20 20 -20 20 'result > 0' 'y * y'
deny square 'proof domain exceeds 256 cases'
source_file tiny -1 1 -1 1 'result > 0' 'y * y'
deny tiny 'proof failed for x=-1, y=0'
source_file finite -1 1 -1 1 'result >= 0' 'y * y'
"$wvl" web Plane finite.rs.wvl -o finite.mjs
echo 'Independent affine rectangles, overflow checks and finite fallback passed'
