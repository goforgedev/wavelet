{
    echo 'module TicketList'
    echo 'import PoolProtocol (keepWaiting)'
    echo 'export Requests, without, copyNext'
    sed -n '/^type Requests =/p; /^fn without(/,/^}$/p;
        /^fn copyNext(/,/^}$/p' "$pool"
} > "$work/fold-api.rs.wvl"
sed 's/without(xs, id, i + 1, next)/copyNext(xs, id, i + 1, next)/' \
    "$work/fold-api.rs.wvl" >"$work/fold-cycle.rs.wvl"
sed 's/without(xs, id, i + 1, next)/without(xs, id, i + 0, next)/' \
    "$work/fold-api.rs.wvl" >"$work/fold-stalled.rs.wvl"
sed 's/without(xs, id, i + 1, next)/without(next, id, i + 1, next)/' \
    "$work/fold-api.rs.wvl" >"$work/fold-mutating.rs.wvl"
sed 's/!keepWaiting(v, id)/!different(v, id)/' \
    "$work/fold-api.rs.wvl" >"$work/fold-other.rs.wvl"
cat >>"$work/fold-other.rs.wvl" <<'WVL'
fn different(value: Int, id: Int) -> Bool
    requires { value > 0 }
{
    value != id || value == 7
}
WVL
sed 's/value > 0/value != 5/' \
    "$work/fold-other.rs.wvl" >"$work/fold-guard.rs.wvl"
for file in "$work/fold-api.rs.wvl" "$base/filter.rs.wvl"; do
    sed 's/without/removeIds/g; s/copyNext/visit/g; s/Requests/Numbers/g' \
        "$file" >"$work/renamed-${file##*/}"
done

{
    echo 'module FilterTrace'
    echo 'import TicketList (Requests, without)'
    echo 'export main'
    echo 'fn main()->Int{let xs0=Requests_empty();'
    for ((i=1;i<=65;i++)); do
        echo "let xs$i=Requests_push(xs$((i-1)),$i);"
    done
    echo 'let result=without(xs65,30,0,xs0); Requests_len(result)}'
} > "$work/over-limit.rs.wvl"

# The unrelated 65 writes still execute and remain visible to a later
# read. Only the version passed to without bounds the filter itself.
{
    echo 'module FilterTrace'
    echo 'import TicketList (Requests, without)'
    echo 'export main'
    echo 'fn check(add:Bool)->Int{let xs0=Requests_empty();'
    for ((i=1;i<=65;i++)); do
        echo "let xs$i=Requests_push(xs$((i-1)),$i);"
    done
    cat <<'WVL'
    let a = Requests_push(xs0, 7);
    let b = if add { Requests_push(a, 5) } else { a };
    let copy = without(b, 7, 0, xs0);
    let keep = Requests_get(xs65, 64);
    let old = Requests_get(a, 0);
    if keep == 65 && old == 7 { Requests_len(copy) } else { -1 }
}
fn main() -> Int
{
    if check(false) == 0 && check(true) == 1 { 42 } else { 0 }
}
WVL
} >"$work/filter-branches.rs.wvl"

filter_call() {
    local api="$work/fold-$2.rs.wvl" source="$base/filter.rs.wvl"
    if [[ $2 == large ]]; then
        api="$work/fold-api.rs.wvl"
        source="$work/over-limit.rs.wvl"
    fi
    if [[ $2 == branches ]]; then
        api="$work/fold-api.rs.wvl"
        source="$work/filter-branches.rs.wvl"
    fi
    if [[ $2 == renamed ]]; then
        api="$work/renamed-fold-api.rs.wvl"
        source="$work/renamed-filter.rs.wvl"
    fi
    "$compiler" run --target "$target" --entry "FilterTrace.$1" \
        "${dispatch_api[0]}" "$api" "$source"
}
filter_reject() {
    if filter_call "$1" "$2" >"$work/out" 2>"$work/err"; then
        echo "$target accepted invalid filter $1 $2" >&2
        exit 1
    fi
    grep -Eiq "$3" "$work/out" "$work/err" || { cat "$work/err"; exit 1; }
}
filter_probes() {
    local bad trap='requires|precondition|unreachable|Wavelet[ _]trap'
    test "$(filter_call main api)" = 42
    test "$(filter_call main renamed)" = 42
    test "$(filter_call main branches)" = 42
    test "$(filter_call main other)" = 0
    test "$(filter_call skip other)" = 42
    filter_reject main guard "$trap"
    for bad in badRead negative past; do
        filter_reject "$bad" api "index out of range|$trap"
    done
    if [[ $target == js ]]; then
        test "$(filter_call main large)" = 64
    else
        filter_reject main large 'filter requires at most 64 writes'
        for bad in cycle stalled mutating; do
            filter_reject main "$bad" 'without: unsupported signature'
        done
    fi
    echo "$target vector filter order, source history and progress passed"
}
