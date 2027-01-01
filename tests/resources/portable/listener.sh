{
    sed 's/, dispatch, finishQueue$/, dispatch, finishQueue, inspectQueue/' "$work/report-api.rs.wvl"
    sed -n '/^fn inspectQueue(/,/^}$/p' "$pool"
} >"$work/listen-api.rs.wvl"
sed '/^fn inspectQueue(/,/^}$/s/queued(invoke(owner, Resume()))/invoke(owner, Resume())/' \
    "$work/listen-api.rs.wvl" >"$work/listen-bypass.rs.wvl"
listen_call() {
    "$compiler" run --target "$target" --entry "ListenerTrace.$1" \
        "${dispatch_api[0]}" "$work/listen-$2.rs.wvl" "$base/listener.rs.wvl"
}
listen_refuse() {
    if listen_call badMode "$1" >"$work/out" 2>"$work/err"; then
        echo "$target accepted incorrect listener mode" >&2
        exit 1
    fi
    grep -Eiq "$2" "$work/out" "$work/err" || { cat "$work/err"; exit 1; }
}
listen_probes() {
    test "$(listen_call main api)" = 42
    listen_refuse api 'requires|precondition|unreachable|Wavelet[ _]trap'
    if [[ $target == js ]]; then
        test "$(listen_call badMode bypass)" = 0
    else
        listen_refuse bypass 'inspectQueue: unsupported signature'
    fi
    echo "$target queue listener passed"
}
