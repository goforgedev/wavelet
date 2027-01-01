{
    sed 's/, admit, submit$/, admit, submit, cancel/' "$work/admit-api.rs.wvl"
    sed -n '/^fn without(/,/^}$/p; /^fn copyNext(/,/^}$/p;
        /^fn cancel(/,/^}$/p' "$pool"
} >"$work/cancel-api.rs.wvl"
# A different removed status must reach the observer, including when
# a real submit took the branch that appends to pending.
sed '/^fn cancel(/,/^}$/s/"cancelled"/"absent"/' \
    "$work/cancel-api.rs.wvl" > "$work/cancel-status.rs.wvl"
cancel_call() {
    "$compiler" run --target "$target" --entry "CancelTrace.$1" \
        "${dispatch_api[0]}" "$work/cancel-$2.rs.wvl" "$base/cancel.rs.wvl"
}
cancel_probes() {
    test "$(cancel_call main api)" = 42
    test "$(cancel_call cycle status)" = 0
    if cancel_call badMode api >"$work/out" 2>"$work/err"; then
        echo "$target accepted manual owner in cancellation" >&2
        exit 1
    fi
    grep -Eiq 'requires|precondition|unreachable|Wavelet[ _]trap' \
        "$work/out" "$work/err" || { cat "$work/err"; exit 1; }
    echo "$target queued cancellation, repeat and authority guards passed"
}
