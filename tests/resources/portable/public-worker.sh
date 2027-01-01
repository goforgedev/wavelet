# Two operand reads and one addition, plus marker and body.
# No single variable tree can be removed from these 3902 operations.
awk 'BEGIN {
    print "module OverBudget\nimport ResourcePool(Owner)\nexport main"
    print "fn main() -> Int {"
    print "    let marker = 7;"
    for (n=1; n<=1300; n++) printf "    let op_%d = marker + %d;\n", n, n
    print "    42\n}"
}' > "$work/over.rs.wvl"

public_worker_call() {
    "$compiler" run --target "$target" --entry "$1" \
        "${dispatch_api[0]}" "$pool" "$2"
}
public_worker_failure() {
    if public_worker_call "$1" "$2" >"$work/out" 2>"$work/err"; then
        echo "$target ignored failure $1" >&2
        exit 1
    fi
    if grep -Exq '42' "$work/out" "$work/err" ||
        ! grep -Eiq "$3" "$work/out" "$work/err"; then
        cat "$work/out" "$work/err" >&2
        exit 1
    fi
}
public_worker_probes() {
    local src="$base/public-worker.rs.wvl"
    public_worker_call PublicWorker.main "$src" > "$work/out"
    printf '7\n1\n41\n42\n42\n' > "$work/expected"
    diff -u "$work/expected" "$work/out"
    public_worker_failure PublicWorker.late "$src" \
        'division by zero|divide by zero|badarith|/ by zero|DivideByZero|unreachable|Wavelet[ _]trap'
    public_worker_failure PublicWorker.refused "$src" \
        'requires|precondition|unreachable|Wavelet[ _]trap'
    if [[ $target == js ]]; then
        test "$(public_worker_call OverBudget.main "$work/over.rs.wvl")" = 42
    else
        public_worker_failure OverBudget.main "$work/over.rs.wvl" \
            '3900-operation emitted frame budget'
    fi
    echo "$target public worker, traps and operation budget passed"
}
