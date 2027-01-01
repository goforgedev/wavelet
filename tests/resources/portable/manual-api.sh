# The exact reference consumer with only the manual API and its
# unchanged dependencies. No replacement library functions.
{
    sed 's/, checkout, release, probe$/, checkout, release, probe, shutdown, inspectState/' \
        "$work/probe-api.rs.wvl"
    sed -n '/^fn shutdown(/,/^}$/p; /^fn inspectState(/,/^}$/p' "$pool"
} >"$work/manual-api.rs.wvl"
sed 's/generation(first) \* 100 + generation(t)/generation(t) * 100 + generation(first)/' \
    "$base/manual.rs.wvl" >"$work/manual-invert.rs.wvl"
sed '/^fn again(/,/^}$/s/let second =/let old = current; let second =/' \
    "$base/manual.rs.wvl" >"$work/manual-shadow.rs.wvl"
# The unsatisfied guard must preempt even a failing slot expression.
sed '/^fn held(/,/^}$/ {
    s/== "granted"/== "unexpected"/
    s/release(o, first)/checkout(o, 1 \/ (Report_held(r) - 1))/
}' "$base/manual.rs.wvl" >"$work/manual-guard.rs.wvl"
# Three extra tail sites bring the chain to nine receiver bodies.
sed '/^fn main(/,/^}$/s/, held)/, one)/' \
    "$base/manual.rs.wvl" >"$work/manual-long.rs.wvl"
cat >>"$work/manual-long.rs.wvl" <<'LOGIC'
fn one(o:Owner,r:Report)->Int needs {State}{inspectState(o,two)}
fn two(o:Owner,r:Report)->Int needs {State}{inspectState(o,three)}
fn three(o:Owner,r:Report)->Int needs {State}{inspectState(o,held)}
LOGIC

manual_call() {
    "$compiler" run --target "$target" --entry ManualReference.main \
        "${dispatch_api[0]}" "$work/manual-api.rs.wvl" "$1"
}
manual_probes() {
    local change
    test "$(manual_call "$base/manual.rs.wvl")" = 102
    test "$(manual_call "$work/manual-invert.rs.wvl")" = 201
    if manual_call "$work/manual-guard.rs.wvl" >"$work/out" 2>"$work/err"; then
        echo "$target did not enforce callback guard" >&2
        exit 1
    fi
    if ! grep -Eiq 'requires|precondition|unreachable|Wavelet[ _]trap' \
        "$work/out" "$work/err" || grep -Eiq \
        'division by zero|/ by zero|badarith|DivideByZero|Wavelet[ _]trap 3' \
        "$work/out" "$work/err"; then
        cat "$work/out" "$work/err" >&2
        exit 1
    fi
    if [[ $target == js ]]; then
        test "$(manual_call "$work/manual-shadow.rs.wvl")" = 0
        test "$(manual_call "$work/manual-long.rs.wvl")" = 102
    else
        for change in shadow long; do
            if manual_call "$work/manual-$change.rs.wvl" >"$work/out" 2>"$work/err"; then
                echo "$target accepted $change callback dispatch" >&2
                exit 1
            fi
            grep -Eiq 'unsupported|invalid (H19 )?block' "$work/err" || \
                { cat "$work/err"; exit 1; }
        done
    fi
    echo "$target original manual consumer passed"
}
