# Compare six handoffs with the actual one-slot queue. The successor
# receives the task, stops the queue, completes and checks the final report.
dispatch_api=("$base/../../../stdlib/resources/pool_protocol.rs.wvl"
    "$work/lease-api.rs.wvl")
for entry in main timed; do
    "$compiler" exec "QueueReference.$entry" "${dispatch_api[0]}" "$pool" \
        "$base/live.rs.wvl" >"$work/queue.$entry"
done
printf '22201\n20201\n20211\n' >"$work/expected"
diff -u "$work/expected" "$work/queue.main"
printf '%s\n' -22201 -20201 -20211 >"$work/expected"
diff -u "$work/expected" "$work/queue.timed"

# Selecting the last waiter only changes the third observation.
sed 's/Requests_get(ready, 0)/Requests_get(ready, Requests_len(ready)-1)/' \
    "$base/dispatch.rs.wvl" >"$work/reversed.rs.wvl"
"$compiler" exec DispatchTrace.compare "${dispatch_api[@]}" \
    "$work/reversed.rs.wvl" >"$work/reversed"
printf '22201\n20201\n22211\n' >"$work/expected"
diff -u "$work/expected" "$work/reversed"

dispatch_reject() {
    local change=$1 pattern=$2
    sed "$change" "$base/dispatch.rs.wvl" >"$work/mutated.rs.wvl"
    if "$compiler" build --target "$target" --entry DispatchTrace.main \
        "${dispatch_api[@]}" "$work/mutated.rs.wvl" -o "$work/bad" \
        >"$work/log" 2>&1; then
        echo "$target accepted invalid dispatch $change" >&2
        exit 1
    fi
    grep -Fq "$pattern" "$work/log" || { cat "$work/log" >&2; exit 1; }
    test ! -e "$work/bad"
}

dispatch_probes() {
    local shifted
    local files=("${dispatch_api[@]}" "$base/dispatch.rs.wvl")
    test "$("$compiler" run --target "$target" --entry DispatchTrace.main \
        "${files[@]}")" = 42
    "$compiler" run --target "$target" --entry DispatchTrace.compare \
        "${files[@]}" >"$work/out"
    diff -u "$work/queue.main" "$work/out"
    "$compiler" run --target "$target" --entry DispatchTrace.timed \
        "${files[@]}" >"$work/out"
    diff -u "$work/queue.timed" "$work/out"
    dispatch_reject 's/let p = invoke/let used=invoke(task,Resume());let p = invoke/' \
        'duplicate linear use'
    dispatch_reject 's/Report("granted", 1, false/Report("granted", 1, 1/' \
        'expected Bool'
    shifted='s/issue(key, 20, 22)/change(Proof(key,20,22))/'
    if [[ $target == js ]]; then
        sed "$shifted" "$base/dispatch.rs.wvl" >"$work/shifted.rs.wvl"
        test "$("$compiler" run --target js --entry DispatchTrace.main \
            "${dispatch_api[@]}" "$work/shifted.rs.wvl")" = 43
    else
        dispatch_reject "$shifted" unsupported
    fi
}
