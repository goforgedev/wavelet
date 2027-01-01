{
    sed 's/slotOf, stamp/slotOf, stamp, issue, changed, seal, finish, statusAt/' \
        "$work/open-api.rs.wvl"
    sed -n '/^fn changed(/,/^}$/p; /^fn manual(/,/^}$/p;
        /^fn finalReport(/,/^}$/p; /^fn finish(/,/^}$/p' "$pool"
    cat <<'END'
fn statusAt(owner:Owner, key:Int)->Owner {
    let s=manual(invoke(owner,Resume()));
    let r=State_last(s);
    let n=stamp(s,key);
    let status=if n>0{"live"}else{if n<0{"returned"}else{"empty"}};
    seal(with_State_last(s,Report(status,Report_held(r),Report_stopped(r),blank())))
}
END
} >"$work/history-api.rs.wvl"
sed 's/let n=stamp(s,key);/let other=stamp(s,key);let n=stamp(s,key);/' \
    "$work/history-api.rs.wvl" >"$work/history-double.rs.wvl"
history_call() {
    "$compiler" run --target "$target" --entry HistoryTrace.main \
        "${dispatch_api[0]}" "$work/history-$1.rs.wvl" "$base/deferred.rs.wvl"
}
deferred_probes() {
    history_call api > "$work/out"
    printf '1\n42\n' > "$work/expected"
    diff -u "$work/expected" "$work/out"
    if [[ $target == js ]]; then
        history_call double > "$work/out"
        diff -u "$work/expected" "$work/out"
    else
        if history_call double >"$work/out" 2>"$work/err"; then
            echo "$target approximated two deferred reads" >&2
            exit 1
        fi
        grep -Fq 'statusAt: unsupported signature' "$work/err" || \
            { cat "$work/err"; exit 1; }
    fi
    echo "$target caller-relative lookup passed"
}
