# The original pool test seeds slot zero only. With a second viable
# generation a second checkout really holds that slot. Finishing with
# that active lease must trap, even if a later branch would return 0.
stamp_limit="$base/../pool/exhaustion.rs.wvl"
sed 's/Stamps_empty()/Stamps_put(Stamps_empty(), 0, -9223372036854775806)/' \
    "$pool" > "$work/near-max.rs.wvl"
sed 's/-9223372036854775806/-9223372036854775805/' \
    "$work/near-max.rs.wvl" > "$work/two-left.rs.wvl"
sed 's/generation(ticket) == 9223372036854775807/generation(ticket) == 1/' \
    "$stamp_limit" > "$work/wrong-final.rs.wvl"
sed 's/, 0, -9223372036854775806/, 0, -9223372036854775805 - 1/' \
    "$work/near-max.rs.wvl" > "$work/computed-start.rs.wvl"
sed 's/Stamps_put(Stamps_empty(),/Stamps_put(Stamps_put(Stamps_empty(), 1, 0),/' \
    "$work/near-max.rs.wvl" > "$work/double-start.rs.wvl"
expiry_probes() {
    local pool="$work/near-max.rs.wvl"
    test "$(public_worker_call PoolExhaustion.main "$stamp_limit")" = 42
    test "$(public_worker_call PoolExhaustion.main "$work/wrong-final.rs.wvl")" = 0
    pool="$work/two-left.rs.wvl"
    public_worker_failure PoolExhaustion.main "$stamp_limit" \
        'requires|precondition|unreachable|Wavelet[ _]trap'
    for pool in "$work/computed-start.rs.wvl" "$work/double-start.rs.wvl"; do
        if [[ $target == js ]]; then
            test "$(public_worker_call PoolExhaustion.main "$stamp_limit")" = 42
        else
            public_worker_failure PoolExhaustion.main "$stamp_limit" \
                'unsupported result type|unsupported signature|invalid H19 block'
        fi
    done
    echo "$target last usable pool stamp and alternate slot passed"
}
