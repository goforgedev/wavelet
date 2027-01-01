# A scalar capture must be a local. A computed value can be evaluated
# once at an explicit let, before the callback is passed to the guard.
{
    sed -n '1,/^export$/p' "$base/public-handoff.rs.wvl"
    echo '    direct'
    sed -n '/^fn scalar(/,$p' "$base/public-handoff.rs.wvl" |
        sed 's/scalar(now, expected)/scalar(now + 0, expected)/'
} > "$work/expression.rs.wvl"
handoff_worker_probes() {
    local src="$base/public-handoff.rs.wvl"
    test "$(public_worker_call PublicHandoff.main "$src")" = 42
    public_worker_failure PublicHandoff.refused "$src" \
        'requires|precondition|unreachable|Wavelet[ _]trap'
    if [[ $target == js ]]; then
        test "$(public_worker_call PublicHandoff.direct "$work/expression.rs.wvl")" = 42
    else
        public_worker_failure PublicHandoff.direct "$work/expression.rs.wvl" \
            'checked direct receiver'
    fi
    echo "$target listener, worker and immutable captures passed"
}
