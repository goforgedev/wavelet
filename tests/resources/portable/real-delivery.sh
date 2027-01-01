delivery_source="$base/../pool/proof/delivery.rs.wvl"
delivery_call() {
    "$compiler" run --target "$target" --entry ActiveChecks.main \
        "${dispatch_api[0]}" "$pool" "$1" "$base/active-delivery.rs.wvl"
}
sed 's/claimUntil(s, 7,/claimUntil(s, 6,/' \
    "$delivery_source" > "$work/early.rs.wvl"
sed 's/let kept = cancel(retry, withdraw);/let kept = cancel(retry, withdraw); let duplicate = cancel(kept, 2);/;s/settle(kept, ticket/settle(duplicate, ticket/' \
    "$delivery_source" > "$work/too-many.rs.wvl"
delivery_probes() {
    test "$(delivery_call "$delivery_source")" = 42
    test "$(delivery_call "$work/early.rs.wvl")" = 0
    if [[ $target != js ]]; then
        if delivery_call "$work/too-many.rs.wvl" > "$work/extra" 2>&1; then
            echo "$target accepted excess stages" >&2
            exit 1
        fi
        grep -Eq 'unsupported signature|unsupported result type|invalid H19 block' "$work/extra" ||
            { cat "$work/extra" >&2; exit 1; }
    fi
    echo "$target original timed delivery, 60 outcomes and limit passed"
}
# The two inputs are genuinely separate values. Equality against two
# alternatives cannot treat a symbolic argument number as a literal.
cat >"$work/two-inputs.rs.wvl" <<'WVL'
module Inputs
import ResourcePool (Owner, Dispatch, modelQueue, submit, finishQueue)
export main
fn probe(a:Int,b:Int)->Int
{
    let source=modelQueue(7,1,2);
    let first=submit(source,1);
    let held=submit(first,a);
    let third=submit(held,b);
    let d=finishQueue(third);
    Dispatch_waiting(d)
}
fn main()->Int
{
    if probe(2,2)==2 && probe(2,3)==1 && probe(3,2)==1 && probe(3,3)==2
    {42} else {0}
}
WVL
sed 's/^    request > latest$/    latest == 0 || latest == 1 || (if latest == 2 {2} else {3}) == request/' \
    "${dispatch_api[0]}" > "$work/two-protocol.rs.wvl"
argument_probes() {
    test "$("$compiler" run --target "$target" --entry Inputs.main \
        "$work/two-protocol.rs.wvl" "$pool" "$work/two-inputs.rs.wvl")" = 42
    echo "$target independent inputs and two alternatives passed"
}
# An equality about the first input cannot constrain the second.
# The possible values include zero. Only (2, 3) admits the last job.
sed 's/^    request > latest$/    latest < 2 || (if latest != 2 {1} else {if request != 3 {1} else {0}}) == 0/' \
    "${dispatch_api[0]}" > "$work/independent.rs.wvl"
sed 's/probe(2,2)==2/probe(2,2)==1/;s/probe(2,3)==1/probe(2,3)==2/;s/probe(3,3)==2/probe(3,3)==1/' \
    "$work/two-inputs.rs.wvl" > "$work/distinct.rs.wvl"
assumption_probes() {
    test "$("$compiler" run --target "$target" --entry Inputs.main \
        "$work/independent.rs.wvl" "$pool" "$work/distinct.rs.wvl")" = 42
    echo "$target equality branch keeps the second input free"
}
