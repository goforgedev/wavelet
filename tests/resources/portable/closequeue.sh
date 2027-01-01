{
    sed 's/, finishQueue$/, finishQueue, stopQueue/' \
        "$work/report-api.rs.wvl"
    sed -n '/^fn stopped(/,/^}$/p; /^fn stopQueue(/,/^}$/p' "$pool"
} >"$work/closing-api.rs.wvl"
sed '/^fn stopped(/,/^}$/s/Requests_empty()/pending(s)/' \
    "$work/closing-api.rs.wvl" >"$work/closing-keep.rs.wvl"
sed '/^fn stopped(/,/^}$/s/held, true/held, false/' \
    "$work/closing-api.rs.wvl" >"$work/closing-live.rs.wvl"

closing_call() {
    "$compiler" run --target "$target" --entry "StopQueueTrace.$1" \
        "${dispatch_api[0]}" "$work/closing-$2.rs.wvl" "$base/closequeue.rs.wvl"
}
closing_reject() {
    if closing_call "$1" "$2" >"$work/out" 2>"$work/err"; then
        echo "$target accepted invalid queue shutdown $1 $2" >&2
        exit 1
    fi
    grep -Eiq "$3" "$work/out" "$work/err" || { cat "$work/err"; exit 1; }
}
closing_probes() {
    test "$(closing_call main api)" = 42
    test "$(closing_call active live)" = 0
    closing_reject badMode api 'requires|precondition|unreachable|Wavelet[ _]trap'
    if [[ $target == js ]]; then
        test "$(closing_call active keep)" = 0
    else
        closing_reject active keep 'stopped: unsupported signature'
    fi
    echo "$target queue shutdown, reset, older history and lease passed"
}
