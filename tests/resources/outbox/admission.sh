#!/usr/bin/env bash
set -euo pipefail
wvl=$1
d=tests/resources/outbox
res=stdlib/resources
policy=$res/outbox_admission.rs.wvl
"$wvl" format --check "$policy"
"$wvl" spec fmt --check "$d/admission.lawspec"
sample() {
    "$wvl" spec test "$d/admission.lawspec" --bindings "$d/admission.rs.wvl" \
        --bindings "$res/receipts.rs.wvl" --bindings "$res/outbox.rs.wvl" \
        --bindings "$1" "${@:2}"
}
sample "$policy" --seed 218 --count 512
sample "$policy" --target browser --seed 42 --count 64

tmp=$2
rejectPolicy() {
    sed "$1" "$policy" >"$tmp/altered.rs.wvl"
    if sample "$tmp/altered.rs.wvl" --seed 218 --count 64 >"$tmp/log" 2>&1; then
        echo "accepted admission policy mutation $1" >&2
        exit 1
    fi
    grep -F "failed law $2" "$tmp/log"
}
rejectPolicy 's/id - head == 1/id - head >= 1/' 'Admission debits'
rejectPolicy 's/amount <= balance/amount > 0/' 'Admission debits'
rejectPolicy '/mayReplay(stream/s/amount, base/amount, 0/' 'Only an exact'

# The process tests must detect broken wiring even with a correct policy.
rejectSession() {
    sed "$1" "$d/session.rs.wvl" >"$tmp/changed.rs.wvl"
    if bash "$d/sites.sh" "$wvl" "$tmp/changed.rs.wvl" >"$tmp/log" 2>&1; then
        echo "accepted sender mutation $1" >&2
        exit 1
    fi
    grep -F "AssertionError [ERR_ASSERTION]: $2" "$tmp/log" || {
        cat "$tmp/log" >&2
        exit 1
    }
}
rejectSession 's/balance - amount/balance/' 'committed job must debit its account'
rejectSession 's/appendJob(s, id, amount)/true/' 'failed append must abort admission'
rejectSession 's/if mayResume(/if id <= base || mayResume(/' \
    'collected admission must stay refused'

rejectPolicy 's/last <= sent/sent >= 0/' 'Cleanup stays inside'
rejectSession 's/mayRelease(s, last, origin, confirmed)/true/' \
    'cleanup requires a committed producer checkpoint'
