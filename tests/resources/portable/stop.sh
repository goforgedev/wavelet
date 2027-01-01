{
    sed 's/slotOf, stamp/slotOf, stamp, issue, changed, seal, finish, shutdown/' \
        "$work/open-api.rs.wvl"
    sed -n '/^fn changed(/,/^}$/p; /^fn manual(/,/^}$/p;
        /^fn finalReport(/,/^}$/p; /^fn finish(/,/^}$/p;
        /^fn shutdown(/,/^}$/p' "$pool"
} >"$work/stop-api.rs.wvl"
# Replacing the checked mode reader with a write must never leave
# stale version ordinals in the enclosing return recipe.
{
    sed '/^fn manual(/,/^}$/d' "$work/stop-api.rs.wvl"
    cat <<'END'
fn manual(s:State)->State{
    let xs=Stamps_put(State_stamps(s),0,42);
    State(State_id(s),State_capacity(s),State_retired(s),xs,
        State_queue(s),State_last(s))
}
END
} >"$work/stop-write.rs.wvl"
stop_call() {
    "$compiler" run --target "$target" --entry "StopTrace.$1" \
        "${dispatch_api[0]}" "$work/stop-${2:-api}.rs.wvl" "$base/stop.rs.wvl"
}
stop_probes() {
    test "$(stop_call main)" = 42
    test "$(stop_call repeated)" = 42
    if stop_call queued >"$work/out" 2>"$work/err"; then
        echo "$target allowed shutdown on a queue owner" >&2
        exit 1
    fi
    if grep -Fxq 66 "$work/out" "$work/err" || ! grep -Eiq \
        'requires|precondition|unreachable|Wavelet[ _]trap' \
        "$work/out" "$work/err"; then
        cat "$work/out" "$work/err" >&2
        exit 1
    fi
    if [[ $target == js ]]; then
        test "$(stop_call main write)" = 0
    else
        if stop_call main write >"$work/out" 2>"$work/err"; then
            echo "$target nested a map write inside a guarded return" >&2
            exit 1
        fi
        grep -Fq 'shutdown: unsupported signature' "$work/err" || \
            { cat "$work/err"; exit 1; }
    fi
    echo "$target manual shutdown passed"
}
