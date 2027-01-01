cat >"$work/choice-decision.rs.wvl" <<'WVL'
module Decision
import ResourcePool (Owner, Dispatch, modelQueue, submit, finishQueue)
export main

fn main() -> Int
{
    let queue = modelQueue(5, 1, 1);
    let d = finishQueue(submit(queue, 1));
    if Dispatch_status(d) == "granted" { 42 } else { Dispatch_id(d) }
}
WVL

# Same typed helper identity, different bodies. Its boolean result
# is unconditional if it returns, but evaluating it can still trap.
sed '/^fn freshRequest(/a\
    requires { request != 1 }
' "${dispatch_api[0]}" >"$work/choice-precondition.rs.wvl"
sed 's/^    request > latest$/    request + 9223372036854775807 > latest || true/' \
    "${dispatch_api[0]}" >"$work/choice-overflow.rs.wvl"
sed 's/^    request > latest$/    request < latest/;s/freshRequest/newOrder/g' \
    "${dispatch_api[0]}" >"$work/choice-reversed.rs.wvl"
sed 's/^    request > latest$/    true || request + 9223372036854775807 > latest/' \
    "${dispatch_api[0]}" >"$work/choice-lazy.rs.wvl"
sed 's/freshRequest/newOrder/g' "$pool" >"$work/choice-variant.rs.wvl"

choice_probes() {
    local dispatch_api=("$work/choice-precondition.rs.wvl")
    public_worker_failure Decision.main "$work/choice-decision.rs.wvl" \
        'requires|precondition|unreachable|Wavelet[ _]trap'
    dispatch_api=("$work/choice-overflow.rs.wvl")
    public_worker_failure Decision.main "$work/choice-decision.rs.wvl" \
        'overflow|unreachable|Wavelet[ _]trap|badarith'
    dispatch_api=("$work/choice-lazy.rs.wvl")
    test "$(public_worker_call Decision.main "$work/choice-decision.rs.wvl")" = 42
    dispatch_api=("$work/choice-reversed.rs.wvl")
    local pool="$work/choice-variant.rs.wvl"
    test "$(public_worker_call Decision.main "$work/choice-decision.rs.wvl")" = 1
    echo "$target typed conditions, contracts and short circuit passed"
}
