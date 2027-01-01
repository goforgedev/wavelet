{
    sed 's/, observeDeadline$/, observeDeadline, checkDeadline/' \
        "$work/watch-api.rs.wvl"
    sed -n '/^fn refusal(/,/^}$/p; /^fn receiptRefusal(/,/^}$/p;
        /^fn validate(/,/^}$/p; /^fn checkDeadline(/,/^}$/p' "$pool"
} >"$work/deadline-api.rs.wvl"
sed '/^fn checkDeadline(/,/^}$/s/slotOf(t), now/slotOf(t), 10/' \
    "$work/deadline-api.rs.wvl" >"$work/deadline-arg.rs.wvl"
sed '/^fn checkDeadline(/,/^}$/s/slotOf(t), now/slotOf(t), earlier(now)/' \
    "$work/deadline-api.rs.wvl" >"$work/deadline-lazy.rs.wvl"
echo 'fn earlier(n:Int)->Int{1/(n-n)}' >>"$work/deadline-lazy.rs.wvl"
deadline_call() {
    "$compiler" run --target "$target" --entry "CheckDeadlineTrace.$1" \
        "${dispatch_api[0]}" "$work/deadline-$2.rs.wvl" "$base/deadline.rs.wvl"
}
deadline_probes() {
    test "$(deadline_call main api)" = 42
    if [[ $target == js ]]; then
        test "$(deadline_call untaken lazy)" = 42
        test "$(deadline_call staleTicket lazy)" = 42
    elif deadline_call main arg >"$work/out" 2>"$work/err"; then
        echo "$target accepted unverified transition operand" >&2
        exit 1
    else
        grep -Eiq 'checkDeadline: unsupported signature' "$work/err" ||
            { cat "$work/err"; exit 1; }
    fi
    echo "$target exact deadline, missing claim and stale receipt passed"
}
