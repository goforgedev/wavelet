{
    sed 's/slotOf, stamp/slotOf, stamp, issue, note/' "$work/open-api.rs.wvl"
    sed -n '/^fn note(/,/^}$/p' "$pool"
} >"$work/report-api.rs.wvl"
# The extra binding must trap even though its result is unused.
sed '/^fn note(/,/^}$/s/let r = State_last(s);/let n=trap(0);let r=State_last(s);/' \
    "$work/report-api.rs.wvl" >"$work/report-trap.rs.wvl"
echo 'fn trap(x:Int)->Int{42/x}' >>"$work/report-trap.rs.wvl"
report_call() {
    "$compiler" run --target "$target" --entry ReportTrace.main \
        "${dispatch_api[0]}" "$work/report-$1.rs.wvl" "$base/note.rs.wvl"
}
note_probes() {
    report_call api >"$work/out"
    printf '1\n42\n' >"$work/expected"
    diff -u "$work/expected" "$work/out"
    if report_call trap >"$work/out" 2>"$work/err"; then
        echo "$target erased a trapping statement in a report" >&2
        exit 1
    fi
    if [[ $target == js ]]; then
        grep -Eiq 'zero|division|/ by' "$work/err"
    else
        grep -Eq 'ResourcePool.note: unsupported signature' "$work/err"
    fi
    echo "$target report updates passed"
}
