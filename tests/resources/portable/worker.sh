{
    sed 's/, completeAt, complete$/, completeAt, complete, delegate, claimTask, claimUntil, Worker/' \
        "$work/completion-api.rs.wvl"
    sed -n '/^fn delegate(/,/^}$/p; /^fn claimTask(/,/^}$/p;
        /^fn claimUntil(/,/^}$/p' "$pool"
} > "$work/worker-api.rs.wvl"
worker_call() {
    "$compiler" run --target "$target" --entry "WorkerTrace.$1" \
        "${dispatch_api[0]}" "$work/worker-$2.rs.wvl" "$3"
}
# Compile only the selected worker and caller for each negative case.
worker_slice() {
    {
        sed -n '1,/^export$/p' "$base/worker.rs.wvl"
        echo "    $1"
        sed -n "/^fn $2(/,/^}$/p; /^fn $1(/,/^}$/p" "$base/worker.rs.wvl"
    } > "$work/$1.rs.wvl"
}
worker_slice timely sink
worker_slice badDeadline sink
worker_slice unheld finish
{
    sed -n '1,/^export$/p' "$base/worker.rs.wvl"
    echo '    order'
    sed -n '/^fn sink(/,/^}$/p; /^fn seen(/,/^}$/p; /^fn order(/,/^}$/p' "$base/worker.rs.wvl"
} > "$work/order.rs.wvl"
sed '/^fn sink(/,/^}$/s/"returned"/"other"/' "$work/timely.rs.wvl" > "$work/chosen.rs.wvl"
sed '/let next = completeAt(o, t, true, 40);/a\
    let reused=invoke(t,Resume());
' "$work/timely.rs.wvl" > "$work/twice.rs.wvl"
sed '/^fn timely(/,/^}$/s/claimUntil(ready, 41, sink)/let alias=sink; claimUntil(ready, 41, alias)/' \
    "$work/timely.rs.wvl" > "$work/alias.rs.wvl"
worker_refuse() {
    if worker_call "$1" api "$2" >"$work/out" 2>"$work/err"; then
        echo "$target accepted invalid worker case $1 $2" >&2
        exit 1
    fi
    grep -Eiq "$3" "$work/out" "$work/err" ||
        { cat "$work/out" "$work/err"; exit 1; }
}
worker_probes() {
    local guard='requires|precondition|unreachable|Wavelet[ _]trap'
    test "$(worker_call main api "$base/worker.rs.wvl")" = 42
    worker_call order api "$work/order.rs.wvl" >"$work/out"
    printf '7\n1\n2\n0\n41\n42\n42\n' >"$work/expected"
    diff -u "$work/expected" "$work/out"
    worker_refuse badDeadline "$work/badDeadline.rs.wvl" "$guard"
    worker_refuse unheld "$work/unheld.rs.wvl" "$guard"
    worker_refuse timely "$work/chosen.rs.wvl" \
        'division by zero|divide by zero|badarith|/ by zero|DivideByZero|unreachable|Wavelet[ _]trap'
    worker_refuse timely "$work/twice.rs.wvl" 'linear|consumed|once|moved'
    if [[ $target == js ]]; then
        test "$(worker_call timely api "$work/alias.rs.wvl")" = 42
    else
        worker_refuse timely "$work/alias.rs.wvl" 'checked direct receiver'
    fi
    # A separate public consumer against the entire unchanged module.
    test "$("$compiler" run --target "$target" --entry ManualReference.main \
        "${dispatch_api[0]}" "$pool" "$base/manual.rs.wvl")" = 102
    echo "$target worker transfer and full pool source passed"
}
