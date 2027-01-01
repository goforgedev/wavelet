# Same ID, slot and generation in both pools. Only the internal
# incarnation distinguishes the two live pools. This is the original
# pool/check.sh mutation against its unmodified consumer.
pair_main="$base/../pool/incarnation.rs.wvl"
sed 's/a == b/true/' "${dispatch_api[0]}" > "$work/same-id.rs.wvl"
sed 's/bind(send, checkout(to, 0))/bind(send, checkout(from, 0))/' \
    "$pair_main" > "$work/alias-source.rs.wvl"
sed 's/let done = finish(shutdown(release(owner, ticket)));/let done = finish(shutdown(release(owner, ticket))); let duplicate = finish(shutdown(other));/' \
    "$pair_main" > "$work/moved-capture.rs.wvl"
sed 's/let check = inspect(other, receive(ticket));/let check = 42;/' \
    "$pair_main" > "$work/lost-capture.rs.wvl"
sed 's/bind(send, checkout(to, 0))/bind(send, alter(checkout(to, 0)))/' \
    "$pair_main" > "$work/computed-capture.rs.wvl"
echo 'fn alter(owner:Owner)->Owner {owner}' >>"$work/computed-capture.rs.wvl"
pair_probes() {
    local src
    test "$(public_worker_call Incarnation.main "$pair_main")" = 42
    test "$("$compiler" run --target "$target" --entry Incarnation.main \
        "$work/same-id.rs.wvl" "$pool" "$pair_main")" = 0
    for src in alias-source moved-capture; do
        public_worker_failure Incarnation.main "$work/$src.rs.wvl" \
            'duplicate linear use'
    done
    public_worker_failure Incarnation.main "$work/lost-capture.rs.wvl" \
        'unconsumed linear values'
    if [[ $target == js ]]; then
        test "$(public_worker_call Incarnation.main "$work/computed-capture.rs.wvl")" = 42
    else
        public_worker_failure Incarnation.main "$work/computed-capture.rs.wvl" \
            'unsupported result type|unsupported signature|invalid H19 block'
    fi
    pair_order
    echo "$target independent owners, identity policy and capture controls passed"
}
# Both instantiations share the same runtime capacity and labels.
# A mutation fails inside the second bind, after the second marker.
sed '/^fn main(/,$d' "$pair_main" > "$work/runtime-owners.rs.wvl"
cat >> "$work/runtime-owners.rs.wvl" <<'WVL'
fn trial(capacity: Int) -> Int needs { State, Console }
{
    let before = print(11);
    let a = checkPair(openPool(7, capacity), openPool(7, capacity));
    let middle = print(22);
    let other = capacity;
    let b = checkPair(openPool(7, capacity), openPool(7, other));
    let after = print(33);
    a + b
}
fn main() -> Int needs { State, Console }
{
    let one = trial(1);
    let none = trial(0);
    one + none
}
WVL
sed 's/let other = capacity;/let other = capacity - 2;/' \
    "$work/runtime-owners.rs.wvl" > "$work/refused-origin.rs.wvl"
sed '/let live =/a\
    let extra = checkPair(openPool(7, 1), openPool(7, 1));
' "$pair_main" > "$work/four-owners.rs.wvl"
pair_order() {
    public_worker_call Incarnation.main "$work/runtime-owners.rs.wvl" > "$work/out"
    printf '11\n22\n33\n11\n22\n33\n84\n' > "$work/expected"
    diff -u "$work/expected" "$work/out"
    public_worker_failure Incarnation.main "$work/refused-origin.rs.wvl" \
        'requires|precondition|unreachable|Wavelet[ _]trap'
    cat "$work/out" "$work/err" | grep -E '^(11|22|33|84)$' > "$work/order"
    printf '11\n22\n' > "$work/expected"
    diff -u "$work/expected" "$work/order"
    if [[ $target == js ]]; then
        test "$(public_worker_call Incarnation.main "$work/four-owners.rs.wvl")" = 42
    else
        public_worker_failure Incarnation.main "$work/four-owners.rs.wvl" \
            'paired observation budget'
    fi
}
