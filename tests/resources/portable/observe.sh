{
    sed 's/slotOf, stamp/slotOf, stamp, finish, inspect, inspectState/' \
        "$work/open-api.rs.wvl"
    sed -n '/^fn inspect(/,/^}$/p; /^fn inspectState(/,/^}$/p;
        /^fn finalReport(/,/^}$/p;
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
    echo "$target direct observer passed"
}
