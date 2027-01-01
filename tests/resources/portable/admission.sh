{
    sed 's/, finishQueue$/, finishQueue, admit, submit/' \
        "$work/report-api.rs.wvl"
    sed -n '/^fn note(/,/^}$/p; /^fn available(/,/^}$/p;
        /^fn admit(/,/^}$/p; /^fn submit(/,/^}$/p' "$pool"
} >"$work/admit-api.rs.wvl"
# Starting the scan at capacity must fail only if a slot is needed.
sed 's/assign(next, available(next, 0))/assign(next, available(next, 2))/' \
    "$work/admit-api.rs.wvl" >"$work/admit-fault.rs.wvl"
# A duplicate continuation in the invalid branch exceeds the checked
# transition grammar. Even if unreachable, it must never be ignored.
sed '/^fn submit(/,/^}$/s/note(next, "invalid")/admit(next, id)/' \
    "$work/admit-api.rs.wvl" >"$work/admit-duplicate.rs.wvl"

cat >"$work/large.rs.wvl" <<'WVL'
module Admission
import ResourcePool (State, Owner, Dispatch, modelQueue, submit, finishQueue)
export main
fn main() -> Int
{
    let o = modelQueue(1, 20, 1);
    let a = submit(o, 3);
    let d = finishQueue(a);
    Dispatch_id(d)
}
WVL

# The 20-slot case previously exhausted the frame with pure copies.
# Proven admission decisions can now handle 35. A 128-slot search
# remains too large after excluding unreachable decisions.
sed 's/modelQueue(1, 20, 1)/modelQueue(1, 35, 1)/' \
    "$work/large.rs.wvl" > "$work/proved.rs.wvl"
sed 's/modelQueue(1, 20, 1)/modelQueue(1, 128, 1)/' \
    "$work/large.rs.wvl" > "$work/oversize.rs.wvl"

admit_call() {
    local src="$base/admission.rs.wvl" api=$2
    if [[ $api == large || $api == proved || $api == oversize ]]; then
        api=api
        src="$work/$2.rs.wvl"
    fi
    "$compiler" run --target "$target" --entry "Admission.$1" \
        "${dispatch_api[0]}" "$work/admit-$api.rs.wvl" "$src"
}
admit_reject() {
    if admit_call "$1" "$2" >"$work/out" 2>"$work/err"; then
        echo "$target accepted unchecked admission $1 $2" >&2
        exit 1
    fi
    grep -Eiq "$3" "$work/out" "$work/err" || { cat "$work/err"; exit 1; }
}
admit_probes() {
    test "$(admit_call main api)" = 42
    test "$(admit_call refused fault)" = 42
    admit_reject first fault 'requires|precondition|unreachable|Wavelet[ _]trap'
    test "$(admit_call main large)" = 3
    test "$(admit_call main proved)" = 3
    if [[ $target == js ]]; then
        test "$(admit_call main duplicate)" = 0
        test "$(admit_call main oversize)" = 3
    else
        admit_reject main duplicate 'submit: unsupported signature'
        admit_reject main oversize 'scan planner exceeded.*frame budget'
    fi
    echo "$target queue admission, search and continuation guards passed"
}
