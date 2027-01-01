# Sourced by check.sh. Extract only the public test surface from the pool.
{
    echo 'module PoolScope'
    echo 'export Requests'
    sed -n '/^type Requests = /p' "$pool"
} >"$work/requests-api.rs.wvl"

request_api=("$base/../../../stdlib/resources/pool_protocol.rs.wvl"
    "$work/requests-api.rs.wvl")
# Use the actual queue to check withdrawal of the first, second and an
# absent request. Stop the queue before settling the remaining holder.
"$compiler" exec QueueReference.main "${request_api[0]}" "$pool" \
    "$base/live.rs.wvl" >"$work/queue"
printf '22201\n20201\n20211\n' >"$work/expected"
diff -u "$work/expected" "$work/queue"

# Selecting the last waiter only changes the third observation.
sed 's/Requests_get(kept, 0)/Requests_get(kept, Requests_len(kept)-1)/' \
    "$base/requests.rs.wvl" >"$work/reversed.rs.wvl"
"$compiler" exec RequestTrace.compare "${request_api[@]}" \
    "$work/reversed.rs.wvl" >"$work/reversed"
printf '22201\n20201\n22211\n' >"$work/expected"
diff -u "$work/expected" "$work/reversed"

fixture boolVector 'type Flags=Vec<Bool>
fn main()->Int{
    let start=Flags_empty();
    let list=Flags_push(start,true);
    let flag=Flags_get(list,0);
    if flag {42}else{0}
}'
fixture tokenVector 'type IDs=Vec<ResourceId>
fn main()->Int needs {State}{
    let start=IDs_empty();
    let list=IDs_push(start,fresh_resource());
    IDs_len(list)
}'
fixture recordVector 'struct Record {a:Int, b:Int}
type Items=Vec<Record>
fn main()->Int{
    let start=Items_empty();
    let list=Items_push(start,Record(20,22));
    Items_len(list)
}'
fixture nestedVector 'type Items=Vec<Int>
type Lists=Vec<Items>
fn main()->Int{
    let start=Lists_empty();
    let list=Lists_push(start,Items_empty());
    Lists_len(list)
}'
fixture vectorParameter 'type Items=Vec<Int>
fn count(items:Items)->Int{Items_len(items)}
fn main()->Int{let xs=Items_empty();count(xs)}'
fixture vectorReturn 'type Items=Vec<Int>
fn make()->Items{Items_empty()}
fn main()->Int{let xs=make();Items_len(xs)}'
fixture vectorNested 'type Items=Vec<Int>
fn main()->Int{Items_len(Items_push(Items_empty(),42))}'
fixture vectorTwoPushes 'type Items=Vec<Int>
fn main()->Int{
    let xs=Items_empty();
    let ys=if true{Items_push(xs,1)}else{Items_push(xs,2)};
    Items_len(ys)
}'

request_trace() {
    "$compiler" run --target "$target" --entry "RequestTrace.$1" \
        "${request_api[@]}" "$base/requests.rs.wvl"
}
request_probes() {
    local id
    request_trace main >"$work/out"
    printf '20\n22\n0\n1\n22\n42\n' >"$work/expected"
    diff -u "$work/expected" "$work/out"
    request_trace compare >"$work/out"
    diff -u "$work/queue" "$work/out"
    request_trace branch >"$work/out"
    printf '1\n22\n2\n42\n' >"$work/expected"
    diff -u "$work/expected" "$work/out"
    test "$(request_trace update)" = 42
    test "$(request_trace skipped)" = 42
    for id in emptyRead negative pastEnd tooFar; do
        if request_trace "$id" >"$work/out" 2>"$work/err"; then
            echo "$target failed to trap in RequestTrace.$id" >&2
            exit 1
        fi
        if grep -Fxq 66 "$work/out" "$work/err" || ! grep -Eiq \
            'Wavelet[ _]trap|index out of range|unreachable' "$work/out" "$work/err"; then
            cat "$work/out" "$work/err" >&2
            exit 1
        fi
    done
    # Even though set fails, both arguments must have been evaluated.
    printf '2\n55\n' >"$work/expected"
    head -2 "$work/out" >"$work/trace"
    diff -u "$work/expected" "$work/trace"
    if [[ "$target" != js ]]; then
        for id in boolVector tokenVector recordVector nestedVector \
            vectorParameter vectorReturn vectorNested vectorTwoPushes; do
            reject "$id" unsupported
        done
    fi
}
