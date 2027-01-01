{
    sed 's/slotOf, stamp/slotOf, stamp, seal, finalReport, finish/' \
        "$work/open-api.rs.wvl"
    sed -n '/^fn finalReport(/,/^}$/p; /^fn finish(/,/^}$/p' "$pool"
} >"$work/drain-api.rs.wvl"

sed 's/let report = finish(owner);/let first = finish(owner); let report = finish(owner);/' \
    "$base/drain.rs.wvl" >"$work/drain-repeat.rs.wvl"
drain_call() {
    "$compiler" run --target "$target" --entry "DrainTrace.$1" \
        "${dispatch_api[0]}" "$work/drain-api.rs.wvl" "$2"
}
drain_probes() {
    local source="$base/drain.rs.wvl"
    test "$(drain_call main "$source")" = 42
    if drain_call busyLive "$source" >"$work/out" 2>"$work/err"; then
        echo "$target allowed a live pool with a checked-out lease to finish" >&2
        exit 1
    fi
    if grep -Fxq 66 "$work/out" "$work/err" || ! grep -Eiq \
        'requires|precondition|unreachable|Wavelet[ _]trap' \
        "$work/out" "$work/err"; then
        cat "$work/out" "$work/err" >&2
        exit 1
    fi
    if drain_call main "$work/drain-repeat.rs.wvl" >"$work/out" 2>"$work/err"; then
        echo "$target allowed an owner to finish twice" >&2
        exit 1
    fi
    grep -Fq 'duplicate linear use' "$work/err" || { cat "$work/err"; exit 1; }
    echo "$target final report passed"
}
