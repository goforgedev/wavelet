{
    sed 's/slotOf, stamp/slotOf, stamp, issue, changed, seal, chooseSlot/' \
        "$work/open-api.rs.wvl"
    sed -n '/^fn changed(/,/^}$/p; /^fn manual(/,/^}$/p;
        /^fn note(/,/^}$/p; /^fn refusal(/,/^}$/p;
        /^fn receiptRefusal(/,/^}$/p' "$pool"
    cat <<'END'
fn chooseSlot(owner:Owner,key:Int,positive:Bool)->Owner {
    let s=manual(invoke(owner,Resume()));
    let n=stamp(s,key);
    if n>0 {
        note(s,refusal(if positive {busy()} else {granted()}))
    }
    else {
        note(s,refusal(if positive {granted()} else {stale()}))
    }
}
END
} >"$work/arm-api.rs.wvl"

sed 's/let n=stamp(s,key);/let n=stamp(s,key);let alias=s;/;
    s/note(s,refusal(if positive {busy()/note(alias,refusal(if positive {busy()/' \
    "$work/arm-api.rs.wvl" >"$work/arm-alias.rs.wvl"
sed 's/let n=stamp(s,key);/let n=stamp(s,key);let other=invoke(owner,Resume());/' \
    "$work/arm-api.rs.wvl" >"$work/arm-twice.rs.wvl"
arm_call() {
    "$compiler" run --target "$target" --entry "GuardedOwner.$1" \
        "${dispatch_api[0]}" "$work/arm-${2:-api}.rs.wvl" "$base/arms.rs.wvl"
}
arm_probes() {
    local entry
    test "$(arm_call main)" = 42
    for entry in trapLeft trapRight; do
        if arm_call "$entry" >"$work/out" 2>"$work/err"; then
            echo "$target skipped the selected branch of $entry" >&2
            exit 1
        fi
        if grep -Fxq 66 "$work/out" "$work/err" || ! grep -Eiq \
            'requires|precondition|unreachable|Wavelet[ _]trap' \
            "$work/out" "$work/err"; then
            cat "$work/out" "$work/err" >&2
            exit 1
        fi
    done
    if arm_call main twice >"$work/out" 2>"$work/err"; then
        echo "$target let the update open an owner twice" >&2
        exit 1
    fi
    grep -Fq 'duplicate linear use' "$work/err" || { cat "$work/err"; exit 1; }
    if [[ $target == js ]]; then
        test "$(arm_call main alias)" = 42
    else
        if arm_call main alias >"$work/out" 2>"$work/err"; then
            echo "$target accepted a different branch receiver" >&2
            exit 1
        fi
        grep -Fq 'chooseSlot: unsupported signature' "$work/err" || \
            { cat "$work/err"; exit 1; }
    fi
    echo "$target guarded owner choices passed"
}
