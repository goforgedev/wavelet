{
    sed 's/slotOf, stamp/slotOf, stamp, issue, changed/' "$work/open-api.rs.wvl"
    sed -n '/^fn changed(/,/^}$/p' "$pool"
} >"$work/write-api.rs.wvl"

# Independent names and computed keys and arguments. A second write,
# a read through a lookup recipe or a leaked snapshot needs a wider ABI.
fixture write-alt 'type Archive=Map<Int,Int>
struct Page{tag:Int, all:Archive}
fn record(p:Page,id:Int,d:Int)->Page{
    let items=Archive_put(Page_all(p),id+1,d+2);
    Page(Page_tag(p)+1,items)
}
fn main()->Int{
    let root=Archive_empty();
    let p=Page(0,root);
    let next=record(p,9,39);
    let all=Page_all(next);
    let found=Archive_get(all,10);
    Page_tag(next)+found
}'
sed '/let items=/a\
    let extra=Archive_put(Page_all(p),id-1,d);
' "$work/write-alt.rs.wvl" >"$work/write-double.rs.wvl"
sed 's/let items=/let result=lookup(p,id);let items=/' \
    "$work/write-alt.rs.wvl" >"$work/write-read.rs.wvl"
cat >>"$work/write-read.rs.wvl" <<'END'
fn lookup(p:Page,id:Int)->Int{
    let all=Page_all(p);
    if Archive_has(all,id){Archive_get(all,id)}else{0}
}
END
sed 's/Page(Page_tag(p)+1,items)/leak(Page(Page_tag(p)+1,items))/' \
    "$work/write-alt.rs.wvl" >"$work/write-leak.rs.wvl"
echo 'fn leak(x:Page)->Page{x}' >>"$work/write-leak.rs.wvl"
write_call() {
    "$compiler" run --target "$target" --entry "WriteTrace.$1" \
        "${dispatch_api[0]}" "$work/write-$2.rs.wvl" "$base/write.rs.wvl"
}

write_probes() {
    write_call main api >"$work/out"
    printf '1\n2\n42\n' >"$work/expected"
    diff -u "$work/expected" "$work/out"
    if write_call fault api >"$work/out" 2>"$work/err"; then
        echo "$target discarded update failure" >&2
        exit 1
    fi
    if grep -Fxq 66 "$work/out" "$work/err" || ! grep -Eiq \
        'requires|precondition|unreachable|Wavelet[ _]trap' \
        "$work/out" "$work/err"; then
        cat "$work/out" "$work/err" >&2
        exit 1
    fi
    test "$("$compiler" run --target "$target" --entry Reject.main \
        "$base/transfer.rs.wvl" "$work/write-alt.rs.wvl")" = 42
    if [[ $target != js ]]; then
        reject write-double 'unsupported signature'
        reject write-read 'unsupported'
        reject write-leak 'unsupported signature'
    fi
    echo "$target record map writes passed"
}
