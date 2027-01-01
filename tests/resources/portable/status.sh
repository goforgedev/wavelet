# Keep the public source unchanged. Exercise its actual contract and all
# seven distinct refusal messages, including a helper in a separate unit.
{
    echo 'module Messages'
    echo 'import PoolProtocol(closed, invalidSlot, busy, exhausted,'
    echo '    wrongPool, returnedAlready, stale)'
    echo 'export refusal'
    sed -n '/^fn refusal(/,/^}$/p; /^fn receiptRefusal(/,/^}$/p' "$pool"
} >"$work/messages.rs.wvl"
messages=("$base/../../../stdlib/resources/pool_protocol.rs.wvl"
    "$work/messages.rs.wvl" "$base/status.rs.wvl")

# The dynamic branch and its Text signature must keep the same type.
fixture dynamicMessage 'fn wrap(s:Text,left:Bool)->Text{
    if left{text_concat("x",s)}else{s}
}
fn main()->Int{if wrap("y",true)=="xy"{42}else{0}}'
fixture stringEntry 'fn main()->Text{"granted"}'
fixture stringSlice 'fn main()->Int{
    let s=text_slice("granted",0,3);
    if s=="gra"{42}else{0}
}'
fixture stringConcat 'fn main()->Int{
    let s=text_concat("gran","ted");
    if s=="granted"{42}else{0}
}'
fixture stringLen 'fn main()->Int{text_len("granted") + 35}'
fixture stringAt 'fn main()->Int{char_code(text_at("*",0))}'
fixture stringChar 'fn main()->Int{
    let x=char_text(char_of(42));
    if x=="*"{42}else{0}
}'
fixture stringNumber 'fn main()->Int{if "0"==0{1}else{42}}'

status_probes() {
    local answer id
    answer=$("$compiler" run --target "$target" --entry StatusTrace.main \
        "${messages[@]}")
    test "$answer" = 42
    if "$compiler" run --target "$target" --entry StatusTrace.trap \
        "${messages[@]}" >"$work/out" 2>"$work/err"; then
        echo "$target bypassed refusal contract" >&2
        exit 1
    fi
    if grep -Fxq 66 "$work/out" "$work/err" || ! grep -Eiq \
        'requires|precondition|unreachable|Wavelet[ _]trap' \
        "$work/out" "$work/err"; then
        cat "$work/out" "$work/err" >&2
        exit 1
    fi
    reject stringNumber 'expected'
    case "$target" in
        wasm|arm64-macos|x86_64-linux)
            reject stringEntry 'unsupported signature'
            reject dynamicMessage 'Reject.wrap: unsupported signature'
            for id in stringSlice stringConcat stringLen stringAt stringChar; do
                reject "$id" unsupported
            done
            ;;
    esac
}
