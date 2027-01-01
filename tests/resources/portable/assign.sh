{
    sed 's/slotOf, stamp/slotOf, stamp, assign/' "$work/open-api.rs.wvl"
    sed -n '/^fn changed(/,/^}$/p; /^fn assign(/,/^}$/p' "$pool"
} >"$work/assign-api.rs.wvl"
{
    sed 's/slotOf, stamp, assign/slotOf, stamp, assign, available/' "$work/assign-api.rs.wvl"
    sed -n '/^fn available(/,/^}$/p' "$pool"
} >"$work/assign-scan.rs.wvl"
cat >"$work/scan.rs.wvl" <<'END_SCAN'
module AssignTrace
import ResourcePool (Access,State,Owner,modelQueue,assign,available)
export scan
fn scan()->Int{
    let a=modelQueue(7,2,1);
    let s=invoke(a,Resume());
    let slot=assign(s,0);
    let held=invoke(slot,Resume());
    available(held,0)
}
END_SCAN
sed '/^fn assign(/,/^}$/s/nextStamp(stamp(s, slot),/nextStamp(stamp(s, slot) + stamp(s, slot),/' \
    "$work/assign-api.rs.wvl" >"$work/assign-double.rs.wvl"

assign_call() {
    "$compiler" run --target "$target" --entry "AssignTrace.$1" \
        "${dispatch_api[0]}" "$work/assign-$2.rs.wvl" "$3"
}
assign_reject() {
    if assign_call "$1" "$2" "$3" >"$work/out" 2>"$work/err"; then
        echo "$target accepted $1 $2" >&2
        exit 1
    fi
    grep -Eiq "$4" "$work/out" "$work/err" || { cat "$work/err"; exit 1; }
}
assign_probes() {
    local src="$base/assign.rs.wvl" entry
    assign_call main api "$src" >"$work/out"
    printf '1\n42\n' >"$work/expected"
    diff -u "$work/expected" "$work/out"
    for entry in bounds occupied; do
        assign_reject "$entry" api "$src" 'requires|precondition|unreachable|Wavelet[ _]trap'
    done
    if [[ $target == js ]]; then
        test "$(assign_call scan scan "$work/scan.rs.wvl")" = 1
        assign_call main double "$src" >"$work/out"
        printf '1\n0\n' >"$work/expected"
        diff -u "$work/expected" "$work/out"
    else
        assign_reject scan scan "$work/scan.rs.wvl" 'available: unsupported signature'
        assign_reject main double "$src" 'assign: unsupported signature'
    fi
    echo "$target slot assignment passed"
}
