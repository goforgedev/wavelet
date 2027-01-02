#!/bin/sh
set -eu
wvl=${1:-wvl}
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
file="$tmp/values.lawspec"
cp "$here/values.lawspec" "$file"
cp "$here/consumer.rs.wvl" "$tmp/"
"$wvl" spec fmt --check "$file"
"$wvl" spec check "$file" > "$tmp/count"
grep -F '5 laws, 2 quantified' "$tmp/count"
# The default may use Hegel. Check the deterministic standalone diagnostic
# contract below separately from Hegel's lawCase and replay identifiers.
"$wvl" spec test "$file" --seed 42 --count 12
"$wvl" spec generate "$file" --target wavelet -o "$tmp/model.rs.wvl"
test "$("$wvl" exec ExampleConsumer.main "$tmp/consumer.rs.wvl" \
    "$tmp/model.rs.wvl")" = 42

reject() {
    sed "$1" "$file" > "$tmp/bad.lawspec"
    if "$wvl" spec test "$tmp/bad.lawspec" --engine standalone --count 12 --seed 42 \
        > "$tmp/log" 2>&1; then
        echo "unexpected success for $1" >&2
        exit 1
    fi
    grep -F "$2" "$tmp/log" || { cat "$tmp/log" >&2; exit 1; }
}

# Test all expectations and the original definition at concrete inputs.
reject 's/expect number point = 17/expect number point = 18/' \
    'failed law a position reads its numeric verse / the next point'
reject 's/point.chapter = 3/point.chapter = 4/' \
    'failed law a position reads its numeric verse / the first point'
reject 's/x = x and y = y/x != 18274/' \
    'failed law both inputs are reflexive / out of order'
reject 's/y = 3 x = 18274/y = 3/' 'must bind every quantified input'
reject 's/x = 18274/y = 18274/' 'duplicate example binding y'
reject 's/x = 18274/z = 18274/' 'unknown example input z'
reject 's/x = 18274/x = "abc"/' 'expected Int16, found Text'
reject 's/the next point/the first point/' 'duplicate example'
reject 's/expect x - y = 18271/expect x/' 'expected Bool, found Int16'
reject 's/expect x - y = 18271//' 'requires at least one expect'
reject 's/x = 18274/x = (18273 + 1)/' 'must be a concrete value'
reject 's/verse = 17/verse = number (Address record {chapter = 3, verse = 17})/' \
    'must be a concrete value'
reject 's/x = x and y = y/x != 18274 implies y = y/' \
    'failed law both inputs are reflexive / out of order'
# A contradicted premise also fails the generated standalone example.
"$wvl" spec generate "$tmp/bad.lawspec" --target wavelet -o "$tmp/bad.rs.wvl"
test "$("$wvl" exec ExampleConsumer.main "$tmp/consumer.rs.wvl" \
    "$tmp/bad.rs.wvl")" = 0

# The bit codec table checks one expected result using another expected
# column. The second law interleaves two tables with an inline example.
file="$tmp/tables.lawspec"
sed 's/row true, "1"/row   true,    "1"/' "$here/tables.lawspec" > "$file"
"$wvl" spec test "$file" --engine standalone --seed 42 --count 12 > "$tmp/result"
grep -F '7 laws, 2 quantified' "$tmp/result"
grep -F 'passed' "$tmp/result"
cmp "$here/tables.lawspec" "$file"
"$wvl" spec fmt --check "$file"
"$wvl" spec generate "$file" --target wavelet -o "$tmp/rows.rs.wvl"
cp "$here/rows.rs.wvl" "$tmp/reader.rs.wvl"
test "$("$wvl" exec TableConsumer.main "$tmp/reader.rs.wvl" \
    "$tmp/rows.rs.wvl")" = 42
reject 's/row true, "1", Present true/row true, "1", Present false/' \
    'failed law each bit is recovered / row 2: true, "1", Present false'
reject 's/row true$/row false/' \
    'failed law each bit has one spelling / table 2, row 1: false'
reject 's/encoded, decoded):/encoded, encoded):/' 'duplicate table column'
reject 's/encoded, decoded):/encoded):/' 'must include every input'
reject 's/spelling, bit):/spelling, bogus):/' 'unknown table column'
reject 's/expect bitText bit = spelling/expect bitText bit = bit/' \
    'expected column conflicts with a law input'
reject 's/row true, "1"/row true, 1/' 'expected Text, found integer'
reject 's/row true$/row true, false/' 'too many table cells'

# Symbolic examples are checked, never counted or lowered into a verdict.
# An application has its own concrete rows and retains all quantified guards.
file="$tmp/templates.lawspec"
cp "$here/templates.lawspec" "$file"
"$wvl" spec test "$file" --engine standalone --seed 42 --count 12 > "$tmp/result"
grep -F '3 laws, 1 quantified' "$tmp/result"
grep -F 'passed' "$tmp/result"
"$wvl" spec generate "$file" --target wavelet -o "$tmp/templates.rs.wvl"
test "$(grep -c '^fn lawCase' "$tmp/templates.rs.wvl")" = 3
grep -F 'fn lawCase2(v_value: Int, v_flag: Bool)' "$tmp/templates.rs.wvl"
grep -F 'fn lawCase3()' "$tmp/templates.rs.wvl"
reject 's/row false$/row "bad"/' 'expected Bool, found Text'
reject 's/value = 8/limit = 8 value = 8/' 'unknown example input limit'
reject 's/flag = true/flag = 1/' 'expected Bool, found integer'
reject 's/row 5, true/row 5, 1/' 'expected Bool, found integer'
reject 's/expect (value <= limit)/expect (value <= missing)/' \
    'unknown name or unsupported expression missing'
reject 's/row true, 8, true/row true, 8, false/' \
    'failed law the bound is eight / row 1: true, 8, false'
reject 's/row true, 8, true/row true, 9, true/' \
    'failed law the bound is eight / row 1: true, 9, true'

# Exercise external :: declarations and expected lists of records.
reject 's/row true, 8, true/row true, 8/' 'missing table cell for expected'
file="$tmp/segments.lawspec"
cp "$here/segments.lawspec" "$file"
cp "$here/segments.rs.wvl" "$tmp/"
"$wvl" spec fmt --check "$file"
"$wvl" spec test "$file" --engine standalone --count 12 --seed 42 \
    --bindings "$tmp/segments.rs.wvl" > "$tmp/result"
grep -F '4 laws, 1 quantified, 1 external function' "$tmp/result"
grep -F 'passed' "$tmp/result"
sed 's/upto = 7/upto = 6/' "$file" > "$tmp/bad.lawspec"
if "$wvl" spec test "$tmp/bad.lawspec" --engine standalone --count 12 --seed 42 \
    --bindings "$tmp/segments.rs.wvl" > "$tmp/log" 2>&1; then
    echo 'unexpected success on a shortened span' >&2
    exit 1
fi
grep -F 'failed law the nonempty input is one whole segment / row 3: "Beth–el"' \
    "$tmp/log"
