# Keep the exact public free-slot search, mutating a single structural
# obligation at a time to check the scalar recognition boundary.
sed '/^fn available(/,/^}$/s/i < State_capacity(s)/i <= State_capacity(s)/' \
    "$work/assign-scan.rs.wvl" >"$work/assign-range.rs.wvl"
sed '/^fn available(/,/^}$/s/available(s, i + 1)/available(s, i + 2)/' \
    "$work/assign-scan.rs.wvl" >"$work/assign-step.rs.wvl"
sed '/^fn available(/,/^}$/s/stamp(s, i)/stamp(s, i + 1)/' \
    "$work/assign-scan.rs.wvl" >"$work/assign-mismatch.rs.wvl"
sed 's/modelQueue(7,2,1)/modelQueue(7,dynamic(2),1)/' "$work/scan.rs.wvl" \
    >"$work/scan-dynamic.rs.wvl"
echo 'fn dynamic(x:Int)->Int{x}' >>"$work/scan-dynamic.rs.wvl"
sed 's/modelQueue(7,2,1)/modelQueue(7,256,1)/' "$work/scan.rs.wvl" \
    >"$work/scan-budget.rs.wvl"

scan_probes() {
    local entry src="$base/scan.rs.wvl" simple="$work/scan.rs.wvl"
    test "$(assign_call main scan "$src")" = 42
    for entry in zero negative huge exhausted; do
        assign_reject "$entry" scan "$src" 'requires|precondition|unreachable|Wavelet[ _]trap'
        if grep -Eiq 'overflow|Wavelet[ _]trap 3' "$work/out" "$work/err"; then
            echo "$target $entry performed an invalid increment" >&2
            exit 1
        fi
    done
    if [[ $target == js ]]; then
        test "$(assign_call scan scan "$work/scan-dynamic.rs.wvl")" = 1
        test "$(assign_call scan scan "$work/scan-budget.rs.wvl")" = 1
        test "$(assign_call scan range "$simple")" = 1
        test "$(assign_call scan mismatch "$simple")" = 0
        assign_reject scan step "$simple" 'requires'
    else
        assign_reject scan scan "$work/scan-dynamic.rs.wvl" 'scan requires a proven literal'
        assign_reject scan scan "$work/scan-budget.rs.wvl" 'scan planner exceeded'
        for entry in range step mismatch; do
            assign_reject scan "$entry" "$simple" 'available: unsupported signature'
        done
    fi
    echo "$target bounded free-slot search passed"
}
