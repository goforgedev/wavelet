{
    sed 's/slotOf, stamp/slotOf, stamp, finish, inspect, inspectOnce, inspectState/' \
        "$work/open-api.rs.wvl"
    sed -n '/^fn inspect(/,/^}$/p; /^fn inspectState(/,/^}$/p;
        /^fn inspectOnce(/,/^}$/p; /^fn finalReport(/,/^}$/p;
        /^fn finish(/,/^}$/p' "$pool"
} >"$work/observer.rs.wvl"
# Same input and output types as seal, but with a different body.
sed '/^fn inspect(/,/^}$/s/next(seal(s),/next(changedOwner(s),/' \
    "$work/observer.rs.wvl" >"$work/substitute.rs.wvl"
cat >>"$work/substitute.rs.wvl" <<'END'
fn changedOwner(s:State)->Owner{
    let r=State_last(s);
    seal(with_State_last(s,
        Report("changed",Report_held(r),Report_stopped(r),blank())))
}
END
sed 's/let done = finish(o);/let done=finish(o);let second=finish(o);/' \
    "$base/observe.rs.wvl" >"$work/observer-duplicate.rs.wvl"
sed 's/inspect(a, quiet)/inspect(a, captured(42))/' \
    "$base/observe.rs.wvl" >"$work/observer-capture.rs.wvl"
cat >>"$work/observer-capture.rs.wvl" <<'END'
fn captured(value:Int,o:Owner,r:Report)->Int{
    let done=finish(o);
    if Report_status(done)==Report_status(r){value}else{0}
}
END
sed 's/inspect(a, quiet)/inspect(a, escaped(quiet))/; /^fn quiet(/i\
type Sink=fn(Owner,Report)->Int
' \
    "$base/observe.rs.wvl" >"$work/observer-escape.rs.wvl"
cat >>"$work/observer-escape.rs.wvl" <<'END'
fn escaped(f:Sink)->Sink{f}
END
once_inputs="$base/observe-once.rs.wvl"
sed 's/expected = consume(tag)/expected = consume(tag) + identity(consume(tag))/' \
    "$once_inputs" >"$work/observer-nested.rs.wvl"
echo 'fn identity(x:Int)->Int{x}' >>"$work/observer-nested.rs.wvl"
sed 's/linear(value + 2)/linear(value \/ (value - 40))/' \
    "$once_inputs" >"$work/observer-strict.rs.wvl"
sed 's/bind(accept, linear(value + 2))/plain/' \
    "$once_inputs" >"$work/observer-plain.rs.wvl"
cat >>"$work/observer-plain.rs.wvl" <<'END'
fn plain(o:Owner,r:Report)->Int{accept(linear(42),o,r)}
END
sed 's/type Tagged = linear Int/struct Pair{a:Int,b:Int}\
type Tagged = linear Pair/; s/linear(value + 2)/linear(Pair(value,2))/;
    s/expected = consume(tag)/pair = consume(tag);let expected=Pair_a(pair)+Pair_b(pair)/' \
    "$once_inputs" >"$work/observer-pair.rs.wvl"
observe_call() {
    "$compiler" run --target "$target" --entry ObserveTrace.main \
        "${dispatch_api[0]}" "$work/$1.rs.wvl" "$2"
}
refuse_observer() {
    if observe_call "$1" "$2" >"$work/out" 2>"$work/err"; then
        echo "$target accepted $1 $2" >&2
        exit 1
    fi
    grep -Fq "$3" "$work/err" || { cat "$work/err"; exit 1; }
}
observe_probes() {
    local kind file
    test "$(observe_call observer "$base/observe.rs.wvl")" = 42
    refuse_observer observer "$work/observer-duplicate.rs.wvl" 'duplicate linear use'
    if [[ $target == js ]]; then
        test "$(observe_call substitute "$base/observe.rs.wvl")" = 0
    else
        refuse_observer substitute "$base/observe.rs.wvl" 'inspect: unsupported signature'
    fi
    for kind in capture escape; do
        file="$work/observer-$kind.rs.wvl"
        if [[ $target == js ]]; then
            test "$(observe_call observer "$file")" = 42
        else
            refuse_observer observer "$file" 'unsupported'
        fi
    done
    test "$(observe_call observer "$once_inputs")" = 42
    refuse_observer observer "$work/observer-nested.rs.wvl" 'duplicate linear use'
    refuse_observer observer "$work/observer-plain.rs.wvl" ': expected'
    if observe_call observer "$work/observer-strict.rs.wvl" >"$work/out" 2>"$work/err"; then
        echo "$target skipped the capture" >&2
        exit 1
    fi
    grep -Eiq 'Wavelet[ _]trap|division by zero|divide by zero|/ by zero|badarith|DivideByZero|unreachable' \
        "$work/err" "$work/out" || { cat "$work/err" "$work/out"; exit 1; }
    if [[ $target == js ]]; then
        test "$(observe_call observer "$work/observer-pair.rs.wvl")" = 42
    else
        if observe_call observer "$work/observer-pair.rs.wvl" >"$work/out" 2>"$work/err"; then
            echo "$target accepted a composite one-use capture" >&2
            exit 1
        fi
        grep -Eq 'invalid (H19 )?block|unsupported signature' "$work/err" || \
            { cat "$work/err"; exit 1; }
    fi
    echo "$target direct and one-use observer passed"
}
