{
    sed -n '1,/^export$/p' "$pool"
    echo '    openPool, modelPool, openQueue, modelQueue, Owner, Lease, State,'
    echo '    Key, Scope, Access, Queue, Requests, Claims, Report, Stamps,'
    echo '    samePool, generation, slotOf'
    sed -n '/^enum Scope$/,/^fn sameScope(/p' "$pool" | sed '$d'
    sed -n '/^fn sameScope(/,/^}$/p; /^fn samePool(/,/^}$/p;
        /^fn unlock(/,/^}$/p; /^fn seal(/,/^}$/p;
        /^fn reveal(/,/^}$/p; /^fn issue(/,/^}$/p;
        /^fn slotOf(/,/^}$/p; /^fn generation(/,/^}$/p; /^fn blank(/,/^}$/p;
        /^fn initial(/,/^}$/p; /^fn start(/,/^}$/p;
        /^fn openPool(/,/^}$/p; /^fn modelPool(/,/^}$/p;
        /^fn openQueue(/,/^}$/p; /^fn modelQueue(/,/^}$/p' "$pool"
} > "$work/open-api.rs.wvl"
# Narrow an inner guard without changing the outer modelPool guard.
sed '/^fn start(/,/^}$/s/capacity >= 0/capacity > 0/' \
    "$work/open-api.rs.wvl" >"$work/narrow.rs.wvl"
# A throwing unused binding inside the nested zero-argument producer
# must prevent treating it as a literal receipt.
sed 's/^    issue(Key(0, Replay()),/    let unused=divide(0); issue(Key(0, Replay()),/' \
    "$work/open-api.rs.wvl" >"$work/fault.rs.wvl"
echo 'fn divide(x:Int)->Int{42/x}' >>"$work/fault.rs.wvl"

opens() {
    "$compiler" run --target "$target" --entry "OpenTrace.$1" \
        "${dispatch_api[0]}" "$work/$2.rs.wvl" "$base/open.rs.wvl"
}
open_trap() {
    local entry=$1 module=$2
    if opens "$entry" "$module" >"$work/out" 2>"$work/err"; then
        echo "$target bypassed opening condition in $entry" >&2
        exit 1
    fi
    if grep -Fxq 66 "$work/out" "$work/err" || ! grep -Eiq \
        'requires|precondition|unreachable|Wavelet[ _]trap' \
        "$work/out" "$work/err"; then
        cat "$work/out" "$work/err" >&2
        exit 1
    fi
}
open_probes() {
    test "$(opens main open-api)" = 42
    open_trap negative open-api
    open_trap badLimit open-api
    open_trap main narrow
    if [[ $target == js ]]; then
        if opens main fault >"$work/out" 2>"$work/err"; then
            echo "JS dropped an unused fault in the default receipt" >&2
            exit 1
        fi
        grep -Eiq 'division by zero|divide by zero' "$work/err" || \
            { cat "$work/err"; exit 1; }
    else
        if "$compiler" build --target "$target" --entry OpenTrace.main \
            "${dispatch_api[0]}" "$work/fault.rs.wvl" "$base/open.rs.wvl" \
            -o "$work/bad" >"$work/log" 2>&1; then
            echo "$target accepted a nonliteral nested default" >&2
            exit 1
        fi
        grep -Fq 'unsupported signature' "$work/log" || { cat "$work/log"; exit 1; }
        test ! -e "$work/bad"
    fi
}
