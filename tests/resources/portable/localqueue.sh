fixture localPass 'type Items=Vec<Int>
struct Wrapper{ id:Int,xs:Items }
fn count(w:Wrapper)->Int{
    let xs=Wrapper_xs(w);
    Items_len(xs)
}
fn main()->Int{let e=Items_empty();let w=Wrapper(0,e);count(w)}'
fixture localReturn 'type Table=Map<Int,Int>
struct Box{ id:Int,xs:Table }
fn make()->Box{let e=Table_empty();Box(42,e)}
fn main()->Int{let b=make();Box_id(b)}'
fixture localProducer 'type Table=Map<Int,Int>
struct Box{ id:Int,xs:Table }
struct Pair{a:Int,b:Int}
fn readId(w:Box)->Pair{Pair(Box_id(w),1)}
fn main()->Int{
    let e=Table_empty();
    let w=Box(42,e);
    let pair=readId(w);
    Pair_a(pair)
}'
fixture localForeign 'type Flags=Vec<Bool>
struct Box{ id:Int,xs:Flags }
fn main()->Int{
    let e=Flags_empty();
    let w=Box(42,e);
    Box_id(w)
}'
fixture localNested 'type Items=Vec<Int>
struct Wrapper{ id:Int,xs:Items }
fn main()->Int{
    let w=Wrapper(42,Items_empty());
    Wrapper_id(w)
}'
fixture localStore 'type Items=Vec<Int>
struct Wrapper{ id:Int,xs:Items }
type Table=Map<Int,Wrapper>
fn main()->Int{
    let xs=Items_empty();
    let empty=Table_empty();
    let w=Wrapper(42,xs);
    let table=Table_put(empty,1,w);
    Table_len(table)
}'

queue_probes() {
    local id
    local files=("${dispatch_api[@]}" "$base/localqueue.rs.wvl")
    "$compiler" run --target "$target" --entry LocalQueue.main \
        "${files[@]}" >"$work/out"
    printf '20\n2\n22\n40\n22\n42\n' >"$work/expected"
    diff -u "$work/expected" "$work/out"
    "$compiler" run --target "$target" --entry LocalQueue.changed \
        "${files[@]}" >"$work/out"
    printf '1\n42\n' >"$work/expected"
    diff -u "$work/expected" "$work/out"
    for id in pastEnd missing; do
        if "$compiler" run --target "$target" --entry "LocalQueue.$id" \
            "${files[@]}" >"$work/out" 2>"$work/err"; then
            echo "$target failed to trap at LocalQueue.$id" >&2
            exit 1
        fi
        if grep -Fxq 66 "$work/out" "$work/err" || ! grep -Eiq \
            'Wavelet[ _]trap|index out of range|missing key|unreachable' \
            "$work/out" "$work/err"; then
            cat "$work/out" "$work/err" >&2
            exit 1
        fi
    done
    if [[ $target != js ]]; then
        for id in localPass localReturn localProducer; do
            reject "$id" 'unsupported signature'
        done
        for id in localNested localForeign localStore; do
            reject "$id" 'unsupported result type'
        done
    fi
}
