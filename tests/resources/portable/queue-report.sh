{
    sed 's/pending, event, Claim/pending, event, Claim, Dispatch, seal, assign, dispatch, finishQueue/' "$work/event-api.rs.wvl"
    sed -n '/^fn changed(/,/^}$/p; /^fn assign(/,/^}$/p;
        /^fn queued(/,/^}$/p; /^fn dispatch(/,/^}$/p;
        /^fn finalReport(/,/^}$/p; /^fn finishQueue(/,/^}$/p' "$pool"
} >"$work/report-api.rs.wvl"
sed '/^fn dispatch(/,/^}$/s/Requests_len(pending(s))/Requests_len(pending(s)) + 1/' \
    "$work/report-api.rs.wvl" >"$work/report-altered.rs.wvl"

report_call() {
    "$compiler" run --target "$target" --entry "QueueReportTrace.$1" \
        "${dispatch_api[0]}" "$work/report-$2.rs.wvl" "$base/queue-report.rs.wvl"
}
report_failure() {
    if report_call "$1" "$2" >"$work/out" 2>"$work/err"; then
        echo "$target accepted unchecked queue report $1 $2" >&2
        exit 1
    fi
    grep -Eiq "$3" "$work/out" "$work/err" || { cat "$work/err"; exit 1; }
}
report_probes() {
    test "$(report_call main api)" = 42
    report_failure badMode api 'requires|precondition|unreachable|Wavelet[ _]trap'
    report_failure liveHeld api 'requires|precondition|unreachable|Wavelet[ _]trap'
    if [[ $target == js ]]; then
        test "$(report_call main altered)" = 0
    else
        report_failure main altered 'dispatch: unsupported signature'
    fi
    echo "$target queue reports passed"
}
