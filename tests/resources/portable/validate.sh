{
    sed 's/slotOf, stamp/slotOf, stamp, issue, validate/' "$work/open-api.rs.wvl"
    sed -n '/^fn validate(/,/^}$/p' "$pool"
} >"$work/validate-api.rs.wvl"

fixture read-compare 'type Archive=Map<Int,Int>
struct Item{extra:Archive, tag:Int}
fn compare(a:Int,b:Int)->Bool{a==b}
fn matches(a:Item,b:Int)->Bool{compare(Item_tag(a),b)}
fn main()->Int{
    let xs=Archive_empty();
    let x=Item(xs,42);
    let a=matches(x,42);
    let b=matches(x,43);
    if a && !b{42}else{0}
}'
sed 's/let a=matches(x,42);/let a=true;/;s/if a && !b/if matches(x,42) \&\& !b/' \
    "$work/read-compare.rs.wvl" >"$work/read-nested.rs.wvl"
sed '/^fn validate(/,/^}$/s/^        n,$/        stamp(s,slotOf(t)),/' \
    "$work/validate-api.rs.wvl" >"$work/validate-history.rs.wvl"

validate_probes() {
    "$compiler" run --target "$target" --entry ReceiptTrace.main \
        "${dispatch_api[0]}" "$work/validate-api.rs.wvl" "$base/validate.rs.wvl" \
        > "$work/out"
    printf '42\n42\n' > "$work/expected"
    diff -u "$work/expected" "$work/out"
    test "$("$compiler" run --target "$target" --entry Reject.main \
        "$base/transfer.rs.wvl" "$work/read-compare.rs.wvl")" = 42
    if [[ $target != js ]]; then
        reject read-nested 'unsupported'
        if "$compiler" build --target "$target" --entry ReceiptTrace.main \
            "${dispatch_api[0]}" "$work/validate-history.rs.wvl" \
            "$base/validate.rs.wvl" -o "$work/bad" >"$work/log" 2>&1; then
            echo "$target allowed an implicit lookup in a frame projection" >&2
            exit 1
        fi
        grep -Fq 'unsupported' "$work/log" || { cat "$work/log"; exit 1; }
        test ! -e "$work/bad"
    fi
    echo "$target pool receipt checks passed"
}
