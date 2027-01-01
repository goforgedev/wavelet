{
    sed 's/, give, resolve$/, give, resolve, Proof, Task, Work, unlockTask, settle, completeAt, complete/' \
        "$work/return-api.rs.wvl"
    sed -n '/^fn unlockTask(/,/^}$/p; /^fn settle(/,/^}$/p;
        /^fn complete(/,/^}$/p; /^fn completeAt(/,/^}$/p' "$pool"
} > "$work/completion-api.rs.wvl"
sed '/^fn completeAt(/,/^}$/s/!clean, true/clean, true/' \
    "$work/completion-api.rs.wvl" > "$work/completion-flip.rs.wvl"
sed '/let expired = complete(/a\
    let again=invoke(work,Resume());
' "$base/completion.rs.wvl" > "$work/completion-double.rs.wvl"
completion_call() {
    "$compiler" run --target "$target" --entry "CompletionTrace.$1" \
        "${dispatch_api[0]}" "$work/completion-$2.rs.wvl" "$3"
}
completion_probes() {
    test "$(completion_call main api "$base/completion.rs.wvl")" = 42
    test "$(completion_call timely flip "$base/completion.rs.wvl")" = 0
    if completion_call main api "$work/completion-double.rs.wvl" \
        >"$work/out" 2>"$work/err"; then
        echo "$target reused a completed task" >&2
        exit 1
    fi
    grep -Eiq 'linear|consumed|once|moved' "$work/out" "$work/err" ||
        { cat "$work/err"; exit 1; }
    echo "$target settlement and timed task completion passed"
}
