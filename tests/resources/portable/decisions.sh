{
    sed 's/slotOf, stamp/slotOf, stamp, seal, finish, checkout, release, shutdown/' \
        "$work/open-api.rs.wvl"
    sed -n '/^fn note(/,/^}$/p; /^fn refusal(/,/^}$/p;
        /^fn receiptRefusal(/,/^}$/p; /^fn changed(/,/^}$/p;
        /^fn manual(/,/^}$/p; /^fn checkout(/,/^}$/p;
        /^fn validate(/,/^}$/p; /^fn release(/,/^}$/p;
        /^fn finalReport(/,/^}$/p; /^fn finish(/,/^}$/p;
        /^fn shutdown(/,/^}$/p' "$pool"
} >"$work/decision-api.rs.wvl"
# This additional contract would fail on every refusal if the write
# arguments, guarded statements or call executed speculatively.
sed 's/nextHeld(Report_held(r), code)/guarded(Report_held(r), code)/' \
    "$work/decision-api.rs.wvl" >"$work/decision-guard.rs.wvl"
cat >>"$work/decision-guard.rs.wvl" <<'END'
fn guarded(held:Int, code:Int)->Int
    requires{code==granted()||code==returned()}
{ nextHeld(held,code) }
END
sed 's/code==granted()||code==returned()/code==returned()/' \
    "$work/decision-guard.rs.wvl" >"$work/decision-fail.rs.wvl"
sed 's/issue(State_id(s), slot, value)/if slot==1{issue(State_id(s),slot,value)}else{blank()}/' \
    "$work/decision-api.rs.wvl" >"$work/decision-opaque.rs.wvl"
decision_call() {
    "$compiler" run --target "$target" --entry "ManualTrace.$1" \
        "${dispatch_api[0]}" "$work/decision-${2:-api}.rs.wvl" "$base/decisions.rs.wvl"
}
decision_probes() {
    decision_call main >"$work/out"
    printf '1\n42\n' >"$work/expected"
    diff -u "$work/expected" "$work/out"
    test "$(decision_call repeated)" = 42
    test "$(decision_call wrong)" = 42
    test "$(decision_call wrong guard)" = 42
    if [[ $target != js ]]; then
        if decision_call main opaque >"$work/out" 2>"$work/err"; then
            echo "$target treated a computed closure as a raw receipt" >&2
            exit 1
        fi
        grep -Fq 'unsupported' "$work/err" || { cat "$work/err"; exit 1; }
    fi
    failed_decision misuse api
    failed_decision wrong fail
    echo "$target manual pool decisions passed"
}
failed_decision() {
    if decision_call "$1" "$2" >"$work/out" 2>"$work/err"; then
        echo "$target skipped a required check in $1 $2" >&2
        exit 1
    fi
    if grep -Fxq 66 "$work/out" "$work/err" || ! grep -Eiq \
        'requires|precondition|unreachable|Wavelet[ _]trap' \
        "$work/out" "$work/err"; then
        cat "$work/out" "$work/err" >&2
        exit 1
    fi
}
