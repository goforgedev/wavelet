{
    sed 's/, checkout, release, probe$/, checkout, release, probe, inspectOnce, inspectState/' \
        "$work/probe-api.rs.wvl"
    sed -n '/^fn inspectOnce(/,/^}$/p; /^fn inspectState(/,/^}$/p' "$pool"
} >"$work/transfer-api.rs.wvl"

# Exercise the reference consumer's opening expression with a short
# receiver that exposes the transferred report and state.
for example in manual nested-observer; do
    sed -n '/^fn main(/,/^}$/p' "$base/$example.rs.wvl" >"$work/$example.entry"
done
cmp "$work/manual.entry" "$work/nested-observer.entry"

nested_call() {
    "$compiler" run --target "$target" --entry "NestedObserver.$1" \
        "${dispatch_api[0]}" "$work/transfer-api.rs.wvl" "$base/nested-observer.rs.wvl"
}
nested_probes() {
    test "$(nested_call main)" = 42
    nested_call order >"$work/out"
    printf '7\n1\n0\n42\n42\n' >"$work/expected"
    diff -u "$work/expected" "$work/out"
    if nested_call trap >"$work/out" 2>"$work/err"; then
        echo "$target ignored owner guard" >&2
        exit 1
    fi
    if grep -Exq '0|42' "$work/out" "$work/err" || ! grep -Eiq \
        'requires|precondition|unreachable|Wavelet[ _]trap' \
        "$work/out" "$work/err"; then
        cat "$work/out" "$work/err" >&2
        exit 1
    fi
    echo "$target nested owner transfer passed"
}
