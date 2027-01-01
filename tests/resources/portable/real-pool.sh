# Keep the actual consumer untouched. An invalid new capacity or an
# impossible receiver precondition must only trap in the selected arm.
pool_smoke="$base/../pool/main.rs.wvl"
sed 's/openPool(17, 1)/openPool(17, -1)/' "$pool_smoke" > "$work/smoke-fails.rs.wvl"
sed 's/Report_status(zero) == "invalid"/Report_status(zero) == "granted"/' \
    "$work/smoke-fails.rs.wvl" > "$work/smoke-skip.rs.wvl"
sed '/^fn observe(/a\
    requires { Report_held(report) == 0 }
' "$pool_smoke" > "$work/smoke-guard.rs.wvl"
# Swap both arms and the comparison, choosing the callback on false.
sed '/^fn main(/,$d' "$pool_smoke" > "$work/smoke-other.rs.wvl"
cat >>"$work/smoke-other.rs.wvl" <<'WVL'
fn main() -> Int needs { State }
{
    let zero = finish(checkout(openPool(1, 0), 0));
    if Report_status(zero) != "invalid"
    {
        0
    }
    else
    {
        inspect(checkout(openPool(17, 1), 0), observe)
    }
}
WVL
smoke_probes() {
    local trap='requires|precondition|unreachable|Wavelet[ _]trap'
    test "$(public_worker_call PoolSmoke.main "$pool_smoke")" = 42
    test "$(public_worker_call PoolSmoke.main "$work/smoke-other.rs.wvl")" = 42
    test "$(public_worker_call PoolSmoke.main "$work/smoke-skip.rs.wvl")" = 0
    public_worker_failure PoolSmoke.main "$work/smoke-fails.rs.wvl" "$trap"
    public_worker_failure PoolSmoke.main "$work/smoke-guard.rs.wvl" "$trap"
    echo "$target conditional pool consumer and failure paths passed"
}
