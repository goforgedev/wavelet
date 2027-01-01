{
    sed 's/slotOf, stamp/slotOf, stamp, manual, queued/' "$work/open-api.rs.wvl"
    sed -n '/^fn manual(/,/^}$/p; /^fn queued(/,/^}$/p' "$pool"
} >"$work/mode-api.rs.wvl"
sed 's/Queue_limit(State_queue(s)) < 0/stamp(s, 1) == 40/' \
    "$work/mode-api.rs.wvl" >"$work/mode-read.rs.wvl"
sed '/^fn manual(/,/^}$/s/^    s$/    with_State_capacity(s, 42)/' \
    "$work/mode-api.rs.wvl" >"$work/mode-replace.rs.wvl"

mode_call() {
    "$compiler" run --target "$target" --entry "ModeTrace.$1" \
        "${dispatch_api[0]}" "$work/mode-$2.rs.wvl" "$base/mode.rs.wvl"
}
mode_probes() {
    local entry id
    test "$(mode_call main api)" = 42
    for entry in queueAsManual manualAsQueue; do
        if mode_call "$entry" api >"$work/out" 2>"$work/err"; then
            echo "$target bypassed mode check $entry" >&2
            exit 1
        fi
        if grep -Fxq 66 "$work/out" "$work/err" || ! grep -Eiq \
            'requires|precondition|unreachable|Wavelet[ _]trap' \
            "$work/out" "$work/err"; then
            cat "$work/out" "$work/err" >&2
            exit 1
        fi
    done
    if [[ $target != js ]]; then
        for id in read replace; do
            if mode_call main "$id" >"$work/out" 2>"$work/err"; then
                echo "$target admitted local frame $id" >&2
                exit 1
            fi
            grep -Fq 'unsupported' "$work/err" || { cat "$work/err"; exit 1; }
        done
    fi
    echo "$target checked local identities passed"
}
