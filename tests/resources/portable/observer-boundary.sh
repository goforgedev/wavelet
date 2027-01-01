# The first inspection sees three late cancellations on the empty
# queue. They must not suppress the first subsequent grant.
sed 's/inspectQueue(submit(owner,20),handed(now,previous))/let pending=cancel(cancel(owner,20),22);let remaining=cancel(pending,21);inspectQueue(submit(remaining,20),handed(now,previous))/' \
    "$work/reference-worker.rs.wvl" > "$work/repeated.rs.wvl"
grep -q 'cancel(cancel(' "$work/repeated.rs.wvl"

observer_boundary_probes() {
    public_worker_call QueueReference.main "$work/repeated.rs.wvl" >"$work/out"
    printf '20101\n-20101\n20101\n' >"$work/expected"
    diff -u "$work/expected" "$work/out"

    # Check the full unchanged caller too. A new implementation may
    # satisfy all six results. A partial expansion is never sufficient.
    if public_worker_call QueueReference.main "$base/live.rs.wvl" \
        >"$work/out" 2>"$work/err"; then
        printf '22201\n20201\n20211\n' >"$work/expected"
        diff -u "$work/expected" "$work/out"
        public_worker_call QueueReference.timed "$base/live.rs.wvl" >"$work/out"
        printf '%s\n' -22201 -20201 -20211 >"$work/expected"
        diff -u "$work/expected" "$work/out"
        echo "$target full queue handoff passed"
    else
        if [[ $target == js ]] || [[ -s "$work/out" ]] ||
            ! grep -Eq '3900-operation frame (and copy )?budget' "$work/err"; then
            cat "$work/out" "$work/err" >&2
            exit 1
        fi
        echo "$target repeated cancellation passed, full handoff exceeds budget"
    fi
}
