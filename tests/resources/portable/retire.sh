{
    sed 's/, stopQueue$/, stopQueue, changed, blank, quarantine/' \
        "$work/closing-api.rs.wvl"
    sed -n '/^fn note(/,/^}$/p; /^fn quarantine(/,/^}$/p' "$pool"
} >"$work/retire-api.rs.wvl"
sed '/^fn quarantine(/,/^}$/s/slotOf(ticket)/0/' \
    "$work/retire-api.rs.wvl" >"$work/retire-key.rs.wvl"
sed '/^fn quarantine(/,/^}$/s/let count =/let extra = Stamps_put(State_stamps(s), 0, 9); let count =/' \
    "$work/retire-api.rs.wvl" >"$work/retire-second.rs.wvl"

retire_call() {
    "$compiler" run --target "$target" --entry "RetireTrace.$1" \
        "${dispatch_api[0]}" "$work/retire-$2.rs.wvl" "$base/retire.rs.wvl"
}
retire_reject() {
    if retire_call "$1" "$2" >"$work/out" 2>"$work/err"; then
        echo "$target accepted invalid retirement $1 $2" >&2
        exit 1
    fi
    grep -Eiq "$3" "$work/out" "$work/err" || { cat "$work/err"; exit 1; }
}
retire_probes() {
    test "$(retire_call main api)" = 42
    test "$(retire_call main key)" = 0
    retire_reject invalid api 'requires|precondition|unreachable|Wavelet[ _]trap'
    if [[ $target == js ]]; then
        test "$(retire_call main second)" = 42
    else
        retire_reject main second 'quarantine: unsupported signature'
    fi
    echo "$target retirement, prior generation and neighbor passed"
}
