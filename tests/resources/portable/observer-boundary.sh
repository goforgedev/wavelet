# The first inspection sees three late cancellations on the empty
# queue. They must not suppress the first subsequent grant.
sed 's/inspectQueue(submit(owner,20),handed(now,previous))/let pending=cancel(cancel(owner,20),22);let remaining=cancel(pending,21);inspectQueue(submit(remaining,20),handed(now,previous))/' \
    "$work/reference-worker.rs.wvl" > "$work/repeated.rs.wvl"
grep -q 'cancel(cancel(' "$work/repeated.rs.wvl"

observer_boundary_probes() {
    public_worker_call QueueReference.main "$work/repeated.rs.wvl" >"$work/out"
    printf '20101\n-20101\n20101\n' >"$work/expected"
    diff -u "$work/expected" "$work/out"

    # Require the full checked-in queue on every backend. A refusal or
    # any prefix of the expected output is a regression.
    public_worker_call QueueReference.main "$base/live.rs.wvl" >"$work/out"
    printf '22201\n20201\n20211\n' >"$work/expected"
    diff -u "$work/expected" "$work/out"
    public_worker_call QueueReference.timed "$base/live.rs.wvl" >"$work/out"
    printf '%s\n' -22201 -20201 -20211 >"$work/expected"
    diff -u "$work/expected" "$work/out"
    echo "$target full queue handoff passed"
}
