{
    sed 's/slotOf, stamp/slotOf, stamp, issue, seal, finish, checkout, release, probe/' \
        "$work/open-api.rs.wvl"
    sed -n '/^fn note(/,/^}$/p; /^fn refusal(/,/^}$/p;
        /^fn receiptRefusal(/,/^}$/p; /^fn changed(/,/^}$/p;
        /^fn manual(/,/^}$/p; /^fn checkout(/,/^}$/p;
        /^fn validate(/,/^}$/p; /^fn release(/,/^}$/p;
        /^fn finalReport(/,/^}$/p; /^fn finish(/,/^}$/p;
        /^fn probe(/,/^}$/p' "$pool"
} >"$work/probe-api.rs.wvl"
sed '/^fn probe(/,/^}$/s/stamp(s, slotOf(t))/stamp(s, slotOf(t)) + stamp(s, slotOf(t))/' \
    "$work/probe-api.rs.wvl" >"$work/probe-double.rs.wvl"
probe_call() {
    "$compiler" run --target "$target" --entry "ProbeTrace.$1" \
        "${dispatch_api[0]}" "$work/probe-$2.rs.wvl" "$base/probe.rs.wvl"
}
probe_probes() {
    test "$(probe_call main api)" = 42
    test "$(probe_call other api)" = 42
    if [[ $target == js ]]; then
        test "$(probe_call main double)" = 0
    else
        if probe_call main double >"$work/out" 2>"$work/err"; then
            echo "$target accepted a nested pair of history lookups" >&2
            exit 1
        fi
        grep -Fq 'probe: unsupported signature' "$work/err" || \
            { cat "$work/err"; exit 1; }
    fi
    echo "$target nonmutating receipt probe passed"
}
