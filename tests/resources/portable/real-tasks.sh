task_smoke="$base/../tasks/main.rs.wvl"
sed 's/Dispatch_id(event) == 2/Dispatch_id(event) == 3/' \
    "$task_smoke" >"$work/tasks-guard.rs.wvl"
sed 's/inspectQueue(next, recipient)/inspectQueue(next, start)/' \
    "$task_smoke" >"$work/tasks-cycle.rs.wvl"
sed 's/worker(Dispatch_ticket(event))/worker(externalTicket(Dispatch_ticket(event)))/' \
    "$task_smoke" >"$work/tasks-computed.rs.wvl"
echo 'fn externalTicket(x: Lease) -> Lease { x }' \
    >>"$work/tasks-computed.rs.wvl"
sed 's/let next = complete(ignored, task, true);/let copy = complete(ignored, task, true); let next = complete(copy, task, true);/' \
    "$task_smoke" >"$work/tasks-duplicate.rs.wvl"
task_consumer_probes() {
    test "$(public_worker_call TaskChecks.main "$task_smoke")" = 42
    public_worker_failure TaskChecks.main "$work/tasks-guard.rs.wvl" \
        'requires|precondition|unreachable|Wavelet[ _]trap'
    public_worker_failure TaskChecks.main "$work/tasks-duplicate.rs.wvl" \
        'duplicate linear use'
    if [[ $target == js ]]; then
        test "$(public_worker_call TaskChecks.main "$work/tasks-computed.rs.wvl")" = 42
    else
        public_worker_failure TaskChecks.main "$work/tasks-computed.rs.wvl" \
            'unsupported signature|invalid H19 block|unsupported worker arguments'
        if "$compiler" build --target "$target" --entry TaskChecks.main \
            "${dispatch_api[0]}" "$pool" "$work/tasks-cycle.rs.wvl" \
            -o "$work/cycle" >"$work/out" 2>&1; then
            echo "$target accepted cyclic delegation" >&2
            exit 1
        fi
        grep -Eq 'unsupported signature|invalid H19 block' "$work/out" ||
            { cat "$work/out" >&2; exit 1; }
        test ! -e "$work/cycle"
    fi
    echo "$target worker transfer, receiver guard and single use passed"
}
