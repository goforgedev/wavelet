{
    sed 's/, blank, quarantine$/, blank, quarantine, give/' \
        "$work/retire-api.rs.wvl"
    sed -n '/^fn without(/,/^}$/p; /^fn copyNext(/,/^}$/p;
        /^fn give(/,/^}$/p; /^fn handoff(/,/^}$/p' "$pool"
} > "$work/give-api.rs.wvl"
sed '/^fn handoff(/,/^}$/s/Requests_get(xs, 0)/Requests_get(xs, 1)/' \
    "$work/give-api.rs.wvl" >"$work/give-fault.rs.wvl"
sed '/^fn give(/,/^}$/s/handoff(released, slotOf(t), xs)/quarantine(released, t)/' \
    "$work/give-api.rs.wvl" >"$work/give-duplicate.rs.wvl"

give_call() {
    "$compiler" run --target "$target" --entry "QueueReturn.$1" \
        "${dispatch_api[0]}" "$work/give-$2.rs.wvl" "$base/give.rs.wvl"
}
give_reject() {
    if give_call "$1" "$2" >"$work/out" 2>"$work/err"; then
        echo "$target accepted invalid return $1 $2" >&2
        exit 1
    fi
    grep -Eiq "$3" "$work/out" "$work/err" || { cat "$work/err"; exit 1; }
}
give_probes() {
    test "$(give_call main api)" = 42
    test "$(give_call idle fault)" = 42
    give_reject next fault 'index out of range|requires|precondition|unreachable|Wavelet[ _]trap'
    if [[ $target == js ]]; then
        test "$(give_call main duplicate)" = 0
    else
        give_reject main duplicate 'give: unsupported signature'
    fi
    echo "$target return, handoff and retirement branches passed"
}
