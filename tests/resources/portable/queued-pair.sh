# Keep the nested statements in lockstep with the original held path.
for src in live queued-pair; do
    sed -n '/^    let pending = submit(submit(o, 20), 22);$/,/^    let remaining = cancel(pending, withdrawn);$/p' \
        "$base/$src.rs.wvl" | sed -n '1,2p' > "$work/$src.submission"
done
test "$(wc -l < "$work/live.submission")" -eq 2
cmp "$work/live.submission" "$work/queued-pair.submission"
sed 's/let right = 1;/let right = 2;/' \
    "$base/capacity-choice.rs.wvl" > "$work/unmatched.rs.wvl"
cat > "$work/live-pair.rs.wvl" <<'WVL'
module PairGuard
import ResourcePool (Owner, Dispatch, openQueue, submit, finishQueue)
export main
fn main() -> Int needs { State }
{
    let o = openQueue(7, 1, 2);
    let pending = submit(submit(o, 20), 22);
    let d = finishQueue(pending);
    Dispatch_held(d)
}
WVL
sed 's/openQueue/modelQueue/g; s/{ State }/{ Console }/;
    s/submit(o, 20), 22/submit(o, seen(20)), seen(22)/' \
    "$work/live-pair.rs.wvl" > "$work/effects.rs.wvl"
echo 'fn seen(n:Int)->Int needs {Console}{let sent=print(n);n}' >> "$work/effects.rs.wvl"
queued_pair_probes() {
    test "$(public_worker_call QueuePair.main "$base/queued-pair.rs.wvl")" = 42
    test "$(public_worker_call CapacityChoice.main "$base/capacity-choice.rs.wvl")" = 42
    public_worker_failure PairGuard.main "$work/live-pair.rs.wvl" \
        'requires|precondition|unreachable|Wavelet[ _]trap'
    if [[ $target == js ]]; then
        test "$(public_worker_call CapacityChoice.main "$work/unmatched.rs.wvl")" = 42
        public_worker_call PairGuard.main "$work/effects.rs.wvl" > "$work/out"
        printf '20\n22\n1\n' > "$work/expected"
        diff -u "$work/expected" "$work/out"
    else
        public_worker_failure CapacityChoice.main "$work/unmatched.rs.wvl" \
            'proven literal capacity'
        public_worker_failure PairGuard.main "$work/effects.rs.wvl" \
            'unsupported transition arguments'
        test ! -s "$work/out"
    fi
    echo "$target nested queue, cancellation and capacity join passed"
}
