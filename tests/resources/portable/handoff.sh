{
    sed 's/, submit, cancel$/, submit, cancel, handoff/' \
        "$work/cancel-api.rs.wvl"
    sed -n '/^fn handoff(/,/^}$/p' "$pool"
} >"$work/pass-api.rs.wvl"
sed '/^fn handoff(/,/^}$/s/Requests_get(xs, 0)/Requests_get(xs, 1)/' \
    "$work/pass-api.rs.wvl" >"$work/pass-next.rs.wvl"

sed 's/handoff(original, 1, ids)/handoff(original, 1, pending(original))/' \
    "$base/handoff.rs.wvl" >"$work/pass-nested.rs.wvl"

pass_nested() {
    "$compiler" run --target "$target" --entry QueueHandoff.main \
        "${dispatch_api[0]}" "$work/pass-api.rs.wvl" "$work/pass-nested.rs.wvl"
}
pass_bound() {
    if [[ $target == js ]]; then
        test "$(pass_nested)" = 42
    elif pass_nested >"$work/out" 2>"$work/err"; then
        echo "$target accepted unbound vector transition" >&2
        exit 1
    else
        grep -q 'unsupported transition arguments' "$work/err" ||
            { cat "$work/err"; exit 1; }
    fi
}
pass_call() {
    "$compiler" run --target "$target" --entry "QueueHandoff.$1" \
        "${dispatch_api[0]}" "$work/pass-$2.rs.wvl" "$base/handoff.rs.wvl"
}
pass_probes() {
    local entry
    pass_bound
    test "$(pass_call main api)" = 42
    test "$(pass_call main next)" = 0
    for entry in empty badSlot; do
        if pass_call "$entry" api >"$work/out" 2>"$work/err"; then
            echo "$target accepted invalid handoff $entry" >&2
            exit 1
        fi
        grep -Eiq 'index out of range|requires|precondition|unreachable|Wavelet[ _]trap' \
            "$work/out" "$work/err" || { cat "$work/err"; exit 1; }
    done
    echo "$target queue handoff, first waiter and slot bounds passed"
}
