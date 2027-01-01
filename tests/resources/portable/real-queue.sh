# Exercise the existing library and caller first. Swapping the withdrawn
# request changes which request inherits the slot, so the old assertion
# must fail. Private constructors are exposed only in a separate test file.
live_queue="$base/../queue/main.rs.wvl"
sed 's/cancel(busy, 2)/cancel(busy, 3)/' "$live_queue" \
    >"$work/queue-other.rs.wvl"
sed '/^fn second(/,/^}$/s/let t =/let generation = constant; let t =/' \
    "$live_queue" >"$work/queue-shadow.rs.wvl"
echo 'fn constant(t: Lease) -> Int { 4 }' >>"$work/queue-shadow.rs.wvl"
sed '/^export$/a\
    Scope, Key, issue, initial,
' "$pool" >"$work/queue-identity.rs.wvl"
queue_consumer_probes() {
    test "$(public_worker_call LiveQueue.main "$live_queue")" = 42
    test "$(public_worker_call LiveQueue.main "$work/queue-other.rs.wvl")" = 0
    if [[ $target == js ]]; then
        test "$(public_worker_call LiveQueue.main "$work/queue-shadow.rs.wvl")" = 0
    else
        public_worker_failure LiveQueue.main "$work/queue-shadow.rs.wvl" \
            'unsupported|invalid H19 block'
    fi
    local pool="$work/queue-identity.rs.wvl"
    test "$(public_worker_call OwnerIdentity.main "$base/identity-branch.rs.wvl")" = 42
    echo "$target live queue and independent pool identities passed"
}
