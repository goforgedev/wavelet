{
    sed 's/slotOf, stamp/slotOf, stamp, pending/' "$work/open-api.rs.wvl"
    sed -n '/^fn pending(/,/^}$/p' "$pool"
} >"$work/pending-api.rs.wvl"
sed '/^fn pending(/,/^}$/s/^    Queue_pending(State_queue(s))$/    let xs=Queue_pending(State_queue(s)); Requests_push(xs,99)/' \
    "$work/pending-api.rs.wvl" >"$work/pending-append.rs.wvl"
sed '/^fn pending(/s/$/ requires { State_capacity(s) < 0 }/' \
    "$work/pending-api.rs.wvl" >"$work/pending-guard.rs.wvl"
sed 's/let current = pending(next)/let current = pending(with_State_queue(s,both))/' \
    "$base/pending.rs.wvl" >"$work/pending-nested.rs.wvl"
sed 's/slotOf, stamp, pending/slotOf, stamp, waitingIds/; s/^fn pending(/fn waitingIds(/' \
    "$work/pending-api.rs.wvl" >"$work/pending-rename.rs.wvl"
sed 's/pending/waitingIds/g;s/Queue_waitingIds/Queue_pending/g' \
    "$base/pending.rs.wvl" >"$work/pending-renamed.rs.wvl"

pending_call() {
    "$compiler" run --target "$target" --entry "PendingTrace.$1" \
        "${dispatch_api[0]}" "$work/pending-$2.rs.wvl" "$3"
}
pending_failure() {
    if pending_call "$1" "$2" "$3" >"$work/out" 2>"$work/err"; then
        echo "$target accepted invalid vector projection $2 $3" >&2
        exit 1
    fi
    grep -Eiq "$4" "$work/out" "$work/err" || { cat "$work/err"; exit 1; }
}
pending_probes() {
    local program="$base/pending.rs.wvl" nested="$work/pending-nested.rs.wvl"
    test "$(pending_call main api "$program")" = 42
    test "$(pending_call main rename "$work/pending-renamed.rs.wvl")" = 42
    if [[ $target == js ]]; then
        test "$(pending_call length append "$program")" = 1
        test "$(pending_call main api "$nested")" = 42
        pending_failure length guard "$program" 'requires'
    else
        pending_failure length append "$program" 'pending: unsupported signature'
        pending_failure length guard "$program" 'pending: unsupported signature'
        pending_failure main api "$nested" 'unsupported|invalid (H19 )?block'
    fi
    echo "$target queued request projection passed"
}
