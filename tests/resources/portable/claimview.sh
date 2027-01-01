{
    sed 's/, finishQueue$/, finishQueue, claimed, timedOut/' \
        "$work/report-api.rs.wvl"
    sed -n '/^fn claimed(/,/^}$/p; /^fn timedOut(/,/^}$/p' "$pool"
} > "$work/claimview-api.rs.wvl"
sed '/^fn claimed(/,/^}$/s/Claim_generation(/Claim_observed(/' \
    "$work/claimview-api.rs.wvl" >"$work/claimview-field.rs.wvl"
sed '/^fn claimed(/,/^}$/s/Claims_get(xs, slot)/Claims_get(xs, slot + 1)/' \
    "$work/claimview-api.rs.wvl" >"$work/claimview-changed.rs.wvl"
view_call() {
    "$compiler" run --target "$target" --entry "ClaimViewTrace.$1" \
        "${dispatch_api[0]}" "$work/claimview-$2.rs.wvl" "$base/claimview.rs.wvl"
}
view_reject() {
    if view_call "$1" "$2" >"$work/out" 2>"$work/err"; then
        echo "$target accepted invalid claim view $1 $2" >&2
        exit 1
    fi
    grep -Eiq "$3" "$work/out" "$work/err" || { cat "$work/err"; exit 1; }
}
view_probes() {
    test "$(view_call main api)" = 42
    test "$(view_call main field)" = 0
    local trap='missing key|requires|precondition|unreachable|Wavelet[ _]trap'
    view_reject missing api "$trap"
    if [[ $target == js ]]; then
        view_reject main changed "$trap"
    else
        view_reject main changed 'claimed: unsupported signature'
    fi
    echo "$target guarded generation, strict timeout and prior versions passed"
}
