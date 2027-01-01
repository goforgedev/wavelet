{
    sed 's/slotOf, stamp, pending/slotOf, stamp, pending, event, Claim/' "$work/pending-api.rs.wvl"
    sed -n '/^fn event(/,/^}$/p' "$pool"
} >"$work/event-api.rs.wvl"
sed '/^fn event(/,/^}$/s/Queue_latest(q), id, xs/Queue_latest(q), Queue_latest(q), xs/' \
    "$work/event-api.rs.wvl" >"$work/event-altered.rs.wvl"
sed '/^fn event(/s/$/ requires { id < 0 }/' "$work/event-api.rs.wvl" >"$work/event-guard.rs.wvl"
sed 's/seen(1), waiting/seen(1), Requests_push(empty,20)/' "$base/event.rs.wvl" \
    >"$work/event-computed.rs.wvl"

event_call() {
    "$compiler" run --target "$target" --entry EventTrace.main \
        "${dispatch_api[0]}" "$work/event-$1.rs.wvl" "$2"
}
event_failure() {
    if event_call "$1" "$2" >"$work/out" 2>"$work/err"; then
        echo "$target accepted invalid queue replacement $1 $2" >&2
        exit 1
    fi
    grep -Eiq "$3" "$work/err" "$work/out" || { cat "$work/err"; exit 1; }
}
event_trace() {
    event_call "$1" "$2" >"$work/out"
    printf '1\n2\n%s\n' "$3" >"$work/expected"
    diff -u "$work/expected" "$work/out"
}
event_probes() {
    event_trace api "$base/event.rs.wvl" 42
    event_trace altered "$base/event.rs.wvl" 0
    if [[ $target == js ]]; then
        event_failure guard "$base/event.rs.wvl" 'requires'
        event_trace api "$work/event-computed.rs.wvl" 42
    else
        event_failure guard "$base/event.rs.wvl" 'event: unsupported signature'
        event_failure api "$work/event-computed.rs.wvl" 'unsupported|invalid (H19 )?block'
    fi
    echo "$target queue event passed"
}
