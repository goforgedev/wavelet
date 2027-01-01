{
    sed 's/, quarantine, give$/, quarantine, give, resolve/' "$work/give-api.rs.wvl"
    sed -n '/^fn claimed(/,/^}$/p; /^fn timedOut(/,/^}$/p;
        /^fn refusal(/,/^}$/p; /^fn receiptRefusal(/,/^}$/p;
        /^fn validate(/,/^}$/p; /^fn resolve(/,/^}$/p' "$pool"
} > "$work/return-api.rs.wvl"
sed '/^fn timedOut(/,/^}$/s/slotOf(t)/1/' \
    "$work/return-api.rs.wvl" >"$work/return-inactive.rs.wvl"

return_call() {
    "$compiler" run --target "$target" --entry "ResolveTrace.$1" \
        "${dispatch_api[0]}" "$work/return-$2.rs.wvl" "$base/resolve.rs.wvl"
}
return_probes() {
    test "$(return_call main api)" = 42
    test "$(return_call idle inactive)" = 42
    if return_call timed inactive >"$work/out" 2>"$work/err"; then
        echo "$target allowed a missing timed claim" >&2
        exit 1
    fi
    grep -Eiq 'missing key|requires|precondition|unreachable|Wavelet[ _]trap' \
        "$work/out" "$work/err" || { cat "$work/err"; exit 1; }
    echo "$target resolve, active and unselected timeout checks passed"
}
