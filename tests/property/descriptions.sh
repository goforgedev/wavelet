#!/usr/bin/env bash
# Run inside the temporary Hegel installation prepared by check.sh.
set -euo pipefail
wvl=$1
fixture=$2
cp "$fixture" parcels.lawspec
"$wvl" spec hegel parcels.lawspec --target js --count 128 > parcel.log
test "$(grep -c '^Hegel passed' parcel.log)" = 5
grep -q 'tracking / description: ready for collection' parcel.log
# The label in the implementation stays the same. Change only the
# expectation inside the description.
sed '/expect label/s/held/missing/' parcels.lawspec > changed.lawspec
"$wvl" spec hegel changed.lawspec --count 128 -o changed
if node changed/test.mjs > parcel.log 2>&1; then
    echo 'Hegel skipped the false documented claim' >&2
    exit 1
fi
failure='Hegel failed lawCase2 tracking / description example 1'
grep -Fq "$failure" parcel.log
blob=$(sed -n 's/.*reproduceFailure("\([^"]*\)").*/\1/p' parcel.log)
test -n "$blob"
if WVL_LAW=lawCase2 WVL_REPLAY="$blob" node changed/test.mjs > replay.log 2>&1; then
    echo 'The description failure did not replay' >&2
    exit 1
fi
grep -Fq 'failed law lawCase2 tracking / description example 1' replay.log
echo 'Hegel executed and replayed a documented expectation'
