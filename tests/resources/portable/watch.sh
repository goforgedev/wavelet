{
    sed 's/, claimed, timedOut$/, claimed, timedOut, observeDeadline/' \
        "$work/claimview-api.rs.wvl"
    sed -n '/^fn note(/,/^}$/p; /^fn observeDeadline(/,/^}$/p' "$pool"
} >"$work/watch-api.rs.wvl"
sed '/^fn observeDeadline(/,/^}$/s/with_Claim_observed/with_Claim_deadline/' \
    "$work/watch-api.rs.wvl" >"$work/watch-field.rs.wvl"

watch_call() {
    "$compiler" run --target "$target" --entry "DeadlineTrace.$1" \
        "${dispatch_api[0]}" "$work/watch-$2.rs.wvl" "$base/watch.rs.wvl"
}
watch_probes() {
    test "$(watch_call main api)" = 42
    test "$(watch_call main field)" = 0
    if watch_call missing api >"$work/out" 2>"$work/err"; then
        echo "$target allowed a deadline read on an empty map" >&2
        exit 1
    fi
    grep -Eiq 'missing key|requires|precondition|unreachable|Wavelet[ _]trap' \
        "$work/out" "$work/err" || { cat "$work/err"; exit 1; }
    echo "$target observed deadline, rollback and earlier snapshot passed"
}
