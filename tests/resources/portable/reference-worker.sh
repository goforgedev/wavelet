# Keep handed and worker exactly as the live consumer declares them.
# The initial dispatch has a blank lease with generation zero. Submit
# a real first request and let the worker check generation progression.
{
    sed '/^fn held(/,$d' "$base/live.rs.wvl"
    cat <<'WVL'
fn started(now:Int,owner:Owner,e:Dispatch)->Int needs {State}
{
    let previous=Dispatch_ticket(e);
    inspectQueue(submit(owner,20),handed(now,previous))
}
fn run(now:Int)->Int needs {State}
{
    let owner=openQueue(7,1,2);
    inspectQueue(owner,started(now))
}
fn main()->Int needs {State,Console}
{
    let first=print(run(49));
    let second=print(run(50));
    run(49)
}
fn timed()->Int needs {State}
{
    run(50)
}
WVL
} > "$work/reference-worker.rs.wvl"
sed 's/generation(previous) + 1/generation(previous) + 2/' \
    "$work/reference-worker.rs.wvl" > "$work/reference-stale.rs.wvl"
reference_worker_probes() {
    public_worker_call QueueReference.main "$work/reference-worker.rs.wvl" >"$work/out"
    printf '20101\n-20101\n20101\n' > "$work/expected"
    diff -u "$work/expected" "$work/out"
    test "$(public_worker_call QueueReference.timed "$work/reference-stale.rs.wvl")" = -1
    echo "$target reference worker, generation, stop and completion passed"
}
