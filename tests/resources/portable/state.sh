# Run the live public pool independently. Only the portable trace sees
# the internal declarations, extracted into the test-only PoolScope unit.
manual=("${dispatch_api[0]}" "$pool" "$base/manual.rs.wvl")
"$compiler" exec ManualReference.main "${manual[@]}" >"$work/manual"
printf '102\n' >"$work/expected"
diff -u "$work/expected" "$work/manual"
state_api=("${dispatch_api[@]}" "$work/messages.rs.wvl")

# Reusing the original generation must change the stale observation.
sed 's/let newStamp = nextStamp(freed, gain);/let newStamp = 1;/' \
    "$base/state.rs.wvl" >"$work/reused.rs.wvl"
test "$("$compiler" exec StateTrace.main "${state_api[@]}" \
    "$work/reused.rs.wvl")" = 0

state_fixture() {
    local name=$1
    cat > "$work/$name.rs.wvl" <<WVL
module Boundary
import PoolScope(State, Scope, Key, Queue, Requests, Claims, Report,
    Stamps, Access, Lease, blank)
export main
$2
WVL
}
constructor='let stamps=Stamps_empty();
    let pending=Requests_empty();
    let claims=Claims_empty();
    let q=Queue(-1,0,0,pending,claims);
    let t=blank();
    let r=Report("ready",0,false,t);
    let s=State(Key(7, Replay()),1,0,stamps,q,r);'
state_fixture inputState "fn use(s:State)->Int{State_capacity(s)}
    fn main()->Int{$constructor use(s)}"
state_fixture outputState "fn make()->State{$constructor s}
    fn main()->Int{let s=make();State_capacity(s)}"
state_fixture exportState "fn main()->State{$constructor s}"
state_fixture ownedState "type Owned=linear State
    fn take(s:Owned)->Int{State_capacity(consume(s))}
    fn main()->Int{$constructor take(linear(s))}"
state_fixture movedFrame "type Token=linear State
    type Owner=once fn(Access)->State
    fn unlock(t:Token,k:Access)->State{consume(t)}
    fn seal(s:State)->Owner{bind(unlock,linear(s))}
    fn relay(o:Owner)->Owner{o}
    fn main()->Int{$constructor
        let first=seal(s);
        let owner=relay(first);
        let recovered=invoke(owner,Resume());
        State_capacity(recovered)
    }"
state_fixture tooWide "struct Large {s:State,x:Int}
    fn main()->Int{$constructor let b=Large(s,1);Large_x(b)}"

state_probes() {
    local id reason
    "$compiler" run --target "$target" --entry StateTrace.main \
        "${state_api[@]}" "$base/state.rs.wvl" >"$work/out"
    diff -u "$work/manual" "$work/out"
    for id in inputState outputState exportState ownedState movedFrame tooWide; do
        local files=("${dispatch_api[@]}" "$work/$id.rs.wvl")
        if [[ "$target" == js && "$id" != exportState ]]; then
            test "$("$compiler" run --target js --entry Boundary.main \
                "${files[@]}")" = 1
            continue
        fi
        if "$compiler" build --target "$target" --entry Boundary.main \
            "${files[@]}" -o "$work/bad" >"$work/log" 2>&1; then
            echo "$target accepted local state across $id" >&2
            exit 1
        fi
        case $id in
            exportState) reason='expected an exported nullary entry' ;;
            tooWide) reason='unsupported result type' ;;
            *) reason='unsupported signature' ;;
        esac
        grep -Fq "$reason" "$work/log" || { cat "$work/log"; exit 1; }
        test ! -e "$work/bad"
    done
}
