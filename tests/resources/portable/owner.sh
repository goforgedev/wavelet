# Renaming every role in the seal, including its module and access enum,
# must preserve the full two-generation observation.
rename='s/PoolScope/Rebranded/g;s/Access/Permit/g;s/Resume/ResumeHere/g;
    s/Token/Parcel/g;s/Owner/Handle/g;s/unlock/unwrapHere/g;s/seal/storeHere/g'
sed "$rename" "$work/lease-api.rs.wvl" >"$work/rewritten-api.rs.wvl"
sed "$rename" "$base/state.rs.wvl" >"$work/rewritten-user.rs.wvl"
# A change at capture or use is observable, even with identical signatures.
sed 's/    consume(t)$/    with_State_capacity(consume(t),9)/' \
    "$work/lease-api.rs.wvl" >"$work/altered-unlock.rs.wvl"
sed 's/linear(s))/linear(with_State_capacity(s,9)))/' \
    "$work/lease-api.rs.wvl" >"$work/altered-seal.rs.wvl"

# A released owner is consumed even if its state is read only once.
owner_case() {
    local id=owner-$1 reason=$2 change=$3
    sed "$change" "$base/state.rs.wvl" >"$work/$id.rs.wvl"
    if "$compiler" build --target "$target" --entry StateTrace.main \
        "${state_api[@]}" "$work/$id.rs.wvl" -o "$work/bad" \
        >"$work/log" 2>&1; then
        echo "$target accepted $id" >&2
        exit 1
    fi
    grep -Fq "$reason" "$work/log" || { cat "$work/log"; exit 1; }
    test ! -e "$work/bad"
}

owner_probes() {
    local id
    "$compiler" run --target "$target" --entry StateTrace.main \
        "${state_api[0]}" "$work/rewritten-api.rs.wvl" "$work/messages.rs.wvl" \
        "$work/rewritten-user.rs.wvl" >"$work/out"
    diff -u "$work/manual" "$work/out"
    for id in altered-unlock altered-seal; do
        local files=("${state_api[0]}" "$work/$id.rs.wvl" "$work/messages.rs.wvl"
            "$base/state.rs.wvl")
        if [[ "$target" == js ]]; then
            "$compiler" run --target js --entry StateTrace.main \
                "${files[@]}" >"$work/out"
            test "$(cat "$work/out")" = 0
            continue
        fi
        if "$compiler" build --target "$target" --entry StateTrace.main \
            "${files[@]}" -o "$work/bad" >"$work/log" 2>&1; then
            echo "$target accepted $id" >&2
            exit 1
        fi
        grep -Fq 'unsupported signature' "$work/log" || { cat "$work/log"; exit 1; }
        test ! -e "$work/bad"
    done
    owner_case oldAlias 'duplicate linear use' \
        's/let active =/let staleOwner=invoke(assigned, Resume());let active =/'
    owner_case twice 'duplicate linear use' \
        's/let start =/let ignored=invoke(owner,Resume());let start =/'
    owner_case dropped 'unconsumed linear values' \
        's/let start =/let leak=seal(initial);let start =/'
    owner_case divergent 'branches consume different linear values' \
        's/let start = invoke(owner, Resume());/let start=if true{invoke(owner,Resume())}else{initial};/'
    owner_case wrongKey 'expected PoolScope.Access' 's/invoke(owner, Resume())/invoke(owner, 0)/'
}
