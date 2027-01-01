{
    sed 's/, checkout, release, probe$/, checkout, release, probe, shutdown/' \
        "$work/probe-api.rs.wvl"
    sed -n '/^fn shutdown(/,/^}$/p' "$pool"
} >"$work/terminal-api.rs.wvl"
sed '/^fn main(/,/^}$/s/let closed =/let shutdown = keep; let closed =/' \
    "$base/terminal.rs.wvl" >"$work/terminal-shadow.rs.wvl"
echo 'fn keep(o:Owner)->Owner{o}' >>"$work/terminal-shadow.rs.wvl"
terminal_call() {
    "$compiler" run --target "$target" --entry "TerminalTrace.$1" \
        "${dispatch_api[0]}" "$work/terminal-api.rs.wvl" "$2"
}
terminal_probes() {
    local terminal="$base/terminal.rs.wvl"
    test "$(terminal_call main "$terminal")" = 42
    test "$(terminal_call after "$terminal")" = 42
    if terminal_call blocked "$terminal" >"$work/out" 2>"$work/err"; then
        echo "$target lost final owner precondition" >&2
        exit 1
    fi
    grep -Eiq 'requires|precondition|unreachable|Wavelet[ _]trap' \
        "$work/out" "$work/err" || { cat "$work/err"; exit 1; }
    if [[ $target == js ]]; then
        test "$(terminal_call main "$work/terminal-shadow.rs.wvl")" = 0
    else
        if terminal_call main "$work/terminal-shadow.rs.wvl" >"$work/out" 2>"$work/err"; then
            echo "$target accepted shadowed owner step" >&2
            exit 1
        fi
        grep -Eiq 'unsupported|invalid (H19 )?block' "$work/err" || \
            { cat "$work/err"; exit 1; }
    fi
    echo "$target terminal receiver chain passed"
}
