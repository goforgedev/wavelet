#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
d=tests/explore/trials
app=lessons/explore
course=$app/course.rs.wvl
spec=$app/specifications/trial.py.lawspec
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_STDLIB=$PWD/stdlib WVL_REFERENCE="$work/disabled"
"$wvl" format --check "$course"
"$wvl" format --check "$d"
"$wvl" spec fmt --check "$spec"
"$wvl" spec check "$spec"
"$wvl" spec generate "$spec" --target wavelet -o "$work/model.rs.wvl"
sample() {
    "$wvl" spec test "$spec" --target "$1" --count 512 --seed 42 \
        --bindings "$d/bindings.rs.wvl" --bindings "$2"
}
sample js "$course"
sample browser "$course"
"$wvl" web Course "$course" -o "$work/course.mjs"
node "$d/replay.mjs" "$work/course.mjs" "$app/fixtures"

# Change one transition in a scratch copy of the actual course, keeping
# every binding and specification unchanged. Compilation failures do not count.
mutant() {
    local broken="$work/broken.rs.wvl"
    sed "$1" "$course" >"$broken"
    if cmp -s "$course" "$broken"; then
        echo "Course mutation did not apply: $1" >&2
        exit 1
    fi
    if sample js "$broken" >"$work/report" 2>&1; then
        echo "Course mutation survived: $1" >&2
        exit 1
    fi
    grep -F "failed law $2" "$work/report" || { cat "$work/report"; exit 1; }
}
mutant 's/Trial_step(t) + 1/Trial_step(t) + 2/' 'Matching movement'
mutant 's/op == goalOp/true/' 'A different operation'
mutant 's/turtle == goalTurtle/true/' 'A different turtle'
mutant 's/value == goalValue/true/' 'The action value'
mutant 's/"short"/"long"/' 'Short and long'
mutant 's/Trial_total(t), 0/Trial_total(t), Trial_step(t)/' 'Wander checks'
mutant 's/Trial_status(t) != "checking"/false/' 'Late observations'
