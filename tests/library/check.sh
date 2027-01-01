#!/usr/bin/env bash
set -euo pipefail
selection=${WVL_LIBRARY_GROUP-all}
if [[ ${2:-} == --utf8 ]]; then selection=archives; fi
if [[ ${2:-} == --headers ]]; then selection=service; fi
case "$selection" in
    all|text|scalar|streams|archives|binary|service) ;;
    *) echo "Unknown WVL_LIBRARY_GROUP '$selection'" >&2; exit 2 ;;
esac
library_group() {
    [[ "$selection" == all || "$selection" == "$1" ]]
}
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$work/disabled"
export GOWORK=off GOPROXY=off GOTOOLCHAIN=local
d=tests/library
node "$d/catalog.mjs" --modules "$selection" >"$work/expected"
: >"$work/verified"
if [[ ${WVL_LIBRARY_HEGEL:-0} == 1 ]]; then
    npm install --offline --ignore-scripts --no-audit --no-fund \
        --prefix "$work" '@hegeldev/hegel@0.6.11'
fi
go build -o "$work/oracle" "$d"/oracle/*.go
reject_mutation() {
    local target=$1 reason=$2
    shift 2
    if "$@" --target "$target" >"$work/failed" 2>&1; then
        echo "Surviving mutation on $target for $reason" >&2
        exit 1
    fi
    grep -F "$target " "$work/failed" | grep -F "failed law $reason" || {
        cat "$work/failed" >&2
        exit 1
    }
}

verify() {
    local area=$1 name=$2 module=$3 mutation=$4 reason=$5
    shift 5
    local test="$d/$area/$name" src="stdlib/$area/$name.rs.wvl"
    local web="$work/$name.mjs" mutant="$work/$name.rs.wvl"
    local args=(--seed 42 --count 512 --bindings "${test}_bindings.rs.wvl")
    local file target
    for file in "$@"; do args+=(--bindings "$file"); done
    local law=("$wvl" spec test "$test.lawspec" --engine standalone "${args[@]}")
    "$wvl" format --check "$src" "${test}_bindings.rs.wvl" "$test.rs.wvl"
    "$wvl" spec fmt --check "$test.lawspec"
    "$wvl" spec check "$test.lawspec"
    "${law[@]}" --bindings "$src"
    if [[ ${WVL_LIBRARY_HEGEL:-0} == 1 ]]; then
        "$wvl" spec hegel "$test.lawspec" "${args[@]}" --bindings "$src" -o "$work/$name"
        node "$work/$name/test.mjs"
    fi
    sed "$mutation" "$src" >"$mutant"
    reject_mutation js "$reason" "${law[@]}" --bindings "$mutant"
    if [[ "$module" == TextReplace ]]; then
        local clipped="$work/window.rs.wvl"
        sed 's/window(s, part, w, pos, pos + size)/window(s, part, w, pos, pos + size - 1)/' "$src" >"$clipped"
        reject_mutation js 'A separator can cross the last candidate of a search window' \
            "${law[@]}" --bindings "$clipped"
    fi
    if [[ "$module" == TextList ]]; then
        local lost="$work/lost.rs.wvl"
        sed 's/scan(s, white, i, j, Segment_pending(a))/scan(s, white, i, j, -1)/' "$src" >"$lost"
        reject_mutation js 'Fields retain pending words across balanced splits' \
            "${law[@]}" --bindings "$lost"
    fi
    if [[ "$module" == TextOrder ]]; then
        local reverse="$work/ties.rs.wvl"
        sed 's/before(b, a, cmp) < 0/before(b, a, cmp) <= 0/' "$src" >"$reverse"
        reject_mutation js 'A tie across otherwise reversed runs preserves the left element' \
            "${law[@]}" --bindings "$reverse"
        local changed="$work/bounds.rs.wvl"
        sed 's/target) < 0/target) <= 0/' "$src" >"$changed"
        reject_mutation js 'Binary search returns the first equal position' \
            "${law[@]}" --bindings "$changed"
    fi
    if [[ "$module" == Csv ]]; then
        local writer="$work/writer.rs.wvl"
        sed 's/containsRune(spaceSet(), char_code(text_at(text, 0)))/false/' "$src" >"$writer"
        reject_mutation js 'Writers double quotes and protect leading whitespace' \
            "${law[@]}" --bindings "$writer"
        local offsets="$work/offset.rs.wvl"
        sed 's/prior + utf8Length/prior + text_len/' "$src" >"$offsets"
        reject_mutation js 'Input offsets count original bytes through physical lines' \
            "${law[@]}" --bindings "$offsets"
        sed 's/1 + utf8Length(text_slice(text, start/1 + text_len(text_slice(text, start/' "$src" >"$offsets"
        reject_mutation js 'Field positions use physical lines and one-based byte columns' \
            "${law[@]}" --bindings "$offsets"
    fi
    if [[ "$module" == ReadBlock ]]; then
        local narrower="$work/narrower.rs.wvl"
        sed 's/offset > 33554432/offset >= 33554432/' "$src" >"$narrower"
        reject_mutation js 'A directory window can reach the exact stream boundary' \
            "${law[@]}" --bindings "$narrower"
    fi
    if [[ "$module" == FloatParse ]]; then
        local bad="$work/decimal.rs.wvl"
        sed 's/power >= 6/power >= 7/' "$src" >"$bad"
        reject_mutation js 'Shortest decimals switch notation at the Go exponents' \
            "${law[@]}" --bindings "$bad"
        sed 's/floor % 2 == 1/floor % 2 == 0/' "$src" >"$bad"
        reject_mutation js 'Equidistant decimal candidates select an even last digit' \
            "${law[@]}" --bindings "$bad"
    fi
    if [[ "$module" == PcgBinary ]]; then
        local extra="$work/extra.rs.wvl"
        sed 's/View_length(v) == 20/View_length(v) >= 20/' "$src" >"$extra"
        reject_mutation js 'A longer buffer needs an explicit frame boundary' \
            "${law[@]}" --bindings "$extra"
    fi
    if [[ "$module" == BinaryFixed ]]; then
        local tight="$work/tight.rs.wvl"
        sed 's/pos <= byte_len(dst) - width/pos < byte_len(dst) - width/' "$src" >"$tight"
        reject_mutation js 'The final complete destination window fits exactly' \
            "${law[@]}" --bindings "$tight"
    fi
    if [[ "$module" == ByteView ]]; then
        local order="$work/no-order.rs.wvl" reverse="$work/no-reverse.rs.wvl"
        sed 's/order(x, y)/0/' "$src" >"$order"
        reject_mutation js 'Unsigned byte ordering breaks a tie by length' \
            "${law[@]}" --bindings "$order"
        sed 's/locate(v, needle, true)/locate(v, needle, false)/' "$src" >"$reverse"
        reject_mutation js 'Both overlapping matches remain inside the window' \
            "${law[@]}" --bindings "$reverse"
    fi
    if [[ "$module" == Archive ]]; then
        local incomplete="$work/incomplete.rs.wvl"
        sed 's/Layout_central(s) + 46 + n/Layout_central(s) + 46/' "$src" >"$incomplete"
        reject_mutation js 'The output budget counts both copies of the name' \
            "${law[@]}" --bindings "$incomplete"
        local reset="$work/reset.rs.wvl"
        sed 's/let start = 4294967295 - previous;/let start = 4294967295;/' "$src" >"$reset"
        reject_mutation js 'The second chunk resumes the first checksum' \
            "${law[@]}" --bindings "$reset"
        local unchecked="$work/unchecked.rs.wvl"
        sed 's/p + 2 < end \&\& crc32(window(v, 0, p)) % 65536 == u(v, p)/p + 2 < end/' "$src" >"$unchecked"
        reject_mutation js 'Gzip preflight checks reserved flags and the optional header CRC' \
            "${law[@]}" --bindings "$unchecked"
        "$wvl" web DescriptorChecks "$@" "$src" "$test.rs.wvl" -o "$web"
    elif [[ "$module" == BinaryBase64 ]]; then
        local noBudget="$work/no-budget.rs.wvl"
        sed 's/if n >= limit/if false/' "$src" >"$noBudget"
        reject_mutation js 'Decoding stops at the byte budget' \
            "${law[@]}" --bindings "$noBudget"
        "$wvl" web Base64Probe "$@" "$src" "$test.rs.wvl" -o "$web"
    elif [[ "$module" == LocalRoute ]]; then
        local lost="$work/lost-anchor.rs.wvl"
        sed 's/let keep = Link_path(r) == ""/let keep = false/' "$src" >"$lost"
        reject_mutation js 'An anchor inherits the query and a question mark replaces it' \
            "${law[@]}" --bindings "$lost"
        "$wvl" web "$module" "$@" "$src" -o "$web"
    elif [[ "$module" == HttpRoutes ]]; then
        local first="$work/first.rs.wvl" head="$work/head.rs.wvl"
        sed 's/best < 0 || subset(r, Rules_get(rs, best))/best < 0/' "$src" >"$first"
        reject_mutation js 'A literal route wins independently of registration order' \
            "${law[@]}" --bindings "$first"
        sed 's/(m == "GET" \&\& request == "HEAD")/false/' "$src" >"$head"
        reject_mutation js 'An explicit HEAD overrides the GET fallback' \
            "${law[@]}" --bindings "$head"
        "$wvl" web "$module" "$@" "$src" -o "$web"
    elif [[ "$module" == UrlQuery ]]; then
        local semicolon="$work/semicolon.rs.wvl"
        sed 's/contains(s, ";")/false/' "$src" >"$semicolon"
        reject_mutation js 'Literal semicolons cannot expose earlier settings' \
            "${law[@]}" --bindings "$semicolon"
        "$wvl" web "$module" "$@" "$src" -o "$web"
    elif [[ "$module" == ContentType ]]; then
        local longer="$work/long-sample.rs.wvl"
        sed 's/window(v, 0, 512)/window(v, 0, 513)/' "$src" >"$longer"
        reject_mutation js 'The first byte after the sample is ignored' \
            "${law[@]}" --bindings "$longer"
        "$wvl" web ContentProbe "$@" "$src" "$test.rs.wvl" -o "$web"
    elif [[ "$module" == HttpHeaders ]]; then
        local append="$work/headers-append.rs.wvl"
        sed 's/insert(h, canonical(key), value, false)/insert(h, canonical(key), value, true)/' "$src" >"$append"
        reject_mutation js 'Replacing and deleting leave prior versions intact' \
            "${law[@]}" --bindings "$append"
        "$wvl" web "$module" "$@" "$src" -o "$web"
    elif [[ "$module" == Utf8Bytes ]]; then
        local suffix="$work/trailing.rs.wvl" prefix="$work/too-short.rs.wvl"
        sed 's/Decoded_size(r) == View_length(v) - i/true/' "$src" >"$suffix"
        reject_mutation js 'A reverse read must end at the window boundary' \
            "${law[@]}" --bindings "$suffix"
        sed 's/a == 244 \&\& b >= 144/a == 244 \&\& b > 144/' "$src" >"$prefix"
        reject_mutation js 'Only an unfinished legal prefix needs more input' \
            "${law[@]}" --bindings "$prefix"
        "$wvl" web Utf8Checks "$@" "$src" "$test.rs.wvl" -o "$web"
    elif [[ "$module" == BinaryHex ]]; then
        local broken="$work/hex-odd.rs.wvl"
        sed 's/if n % 2 == 1/if false/' "$src" >"$broken"
        reject_mutation js 'A single valid final digit is incomplete' \
            "${law[@]}" --bindings "$broken"
        "$wvl" web HexProbe "$@" "$src" "$test.rs.wvl" -o "$web"
    elif [[ "$module" == IntOrder ]]; then
        local swapped="$work/swapped.rs.wvl"
        sed 's/Ints_concat(Run_data(a), Run_data(b))/Ints_concat(Run_data(b), Run_data(a))/' "$src" >"$swapped"
        reject_mutation js 'Merging across chunks retains duplicate runs' \
            "${law[@]}" --bindings "$swapped"
        "$wvl" web IntOrder "$src" -o "$web"
        go run "$test/scale.go" "${WVL_LIBRARY_SORT_SIZE:-65536}" | \
            node --stack-size=256 "$test/scale.mjs" "$web"
    elif [[ "$module" == WideArithmetic ]]; then
        local negative="$work/no-signed-minimum.rs.wvl"
        sed 's/negative \&\& high == min/false/' "$src" >"$negative"
        reject_mutation js 'The signed minimum is a valid negative product only' \
            "${law[@]}" --bindings "$negative"
        "$wvl" web WideArithmetic "$@" "$src" -o "$web"
        if [[ -n ${WVL_LIBRARY_XGO_NG:-} ]]; then
            bash "$d/xgo/wide/check.sh" "$WVL_LIBRARY_XGO_NG" "$web"
        fi
    elif [[ "$module" == Pcg ]]; then
        local biased="$work/retry.rs.wvl"
        sed 's/low < Rem64(1, 0, n)/false/' "$src" >"$biased"
        reject_mutation js 'A rejected draw consumes budget and advances the replay cursor' \
            "${law[@]}" --bindings "$biased"
        "$wvl" web Pcg "$@" "$src" -o "$web"
    elif [[ "$module" == Rfc3339 ]]; then
        local unknownZone="$work/unknown-zone.rs.wvl"
        sed 's/offset(s, i) != 0/true/' "$src" >"$unknownZone"
        reject_mutation js 'An unknown local offset must not silently become UTC' \
            "${law[@]}" --bindings "$unknownZone"
        "$wvl" web Rfc3339 "$@" "$src" -o "$web"
    elif [[ "$module" == DurationText ]]; then
        local lost="$work/micro.rs.wvl"
        sed 's/ || tag == "μs"//' "$src" >"$lost"
        reject_mutation js 'Both micro signs and ASCII us express the same interval' \
            "${law[@]}" --bindings "$lost"
        "$wvl" web "$module" "$@" "$src" -o "$web"
    elif [[ "$module" == Duration ]]; then
        local partial="$work/ms.rs.wvl" indefinite="$work/zero.rs.wvl"
        sed 's/ns % 1000000 != 0/false/' "$src" >"$partial"
        reject_mutation js 'Workers require positive whole milliseconds' \
            "${law[@]}" --bindings "$partial"
        sed '/if now < 0/,/else/s/^        -1$/        0/' "$src" >"$indefinite"
        reject_mutation js 'A failed deadline never turns off expiry' \
            "${law[@]}" --bindings "$indefinite"
        "$wvl" web "$module" "$@" "$src" -o "$web"
    elif [[ "$module" == StructuredLog ]]; then
        local exposed="$work/exposed.rs.wvl" active="$work/active.rs.wvl"
        sed 's/if !Keys_has(Policy_allowed(p), Attribute_name(a))/if false/' "$src" >"$exposed"
        reject_mutation js 'Unlisted field values cannot alter output' \
            "${law[@]}" --bindings "$exposed"
        sed 's/if cancelled$/if false/' "$src" >"$active"
        reject_mutation js 'Cancellation prevents both ordinary and filtered output' \
            "${law[@]}" --bindings "$active"
        "$wvl" web LogProbe "$@" "$src" "$test.rs.wvl" -o "$web"
    elif [[ "$module" == SqlScan ]]; then
        local unknown="$work/scan-marker.rs.wvl"
        sed 's/marker != "0"/false/' "$src" >"$unknown"
        reject_mutation js 'An absent or contradictory marker is an error' \
            "${law[@]}" --bindings "$unknown"
        "$wvl" web ScanProbe "$@" "$src" "$test.rs.wvl" -o "$web"
    elif [[ "$module" == MediaType ]]; then
        local general="$work/general.rs.wvl"
        sed 's/r > best || (r == best \&\& q > quality)/q > quality/' "$src" >"$general"
        reject_mutation js 'A more specific exclusion wins over wildcards' \
            "${law[@]}" --bindings "$general"
        "$wvl" web MediaProbe "$@" "$src" "$test.rs.wvl" -o "$web"
    elif [[ "$module" == ProblemRead ]]; then
        local title="$work/problem-title.rs.wvl"
        sed 's/!exact(o, "title", title)/false/' "$src" >"$title"
        reject_mutation js 'The type and title must match the error status' \
            "${law[@]}" --bindings "$title"
        "$wvl" web ProblemReadProbe "$@" "$src" "$test.rs.wvl" -o "$web"
    elif [[ "$module" == HttpProblem ]]; then
        local invalid="$work/invalid-problem.rs.wvl"
        sed 's/|| title == ""/|| false/' "$src" >"$invalid"
        reject_mutation js 'Only recognized errors have prepared bodies' \
            "${law[@]}" --bindings "$invalid"
        "$wvl" web ProblemProbe "$@" "$src" "$test.rs.wvl" -o "$web"
    elif [[ "$module" == JsonMarshal ]]; then
        local unsorted="$work/unsorted.rs.wvl" injected="$work/injected.rs.wvl"
        sed 's/sorted(Index_keys(index))/Index_keys(index)/' "$src" >"$unsorted"
        reject_mutation js 'Map ordering compares keys before escaping' \
            "${law[@]}" --bindings "$unsorted"
        sed 's/numeric(w, s)/emit(w, s)/' "$src" >"$injected"
        reject_mutation js 'Numbers cannot introduce extra tokens into a reply' \
            "${law[@]}" --bindings "$injected"
        "$wvl" web MarshalProbe "$@" "$src" "$test.rs.wvl" -o "$web"
    elif [[ "$module" == JsonObject ]]; then
        local duplicate="$work/object-repeat.rs.wvl"
        sed 's/if unique && seen > 0/if unique \&\& seen > 1/' "$src" >"$duplicate"
        reject_mutation js 'Unique objects reject escaped duplicate keys' \
            "${law[@]}" --bindings "$duplicate"
        local decimal="$work/object-decimal.rs.wvl"
        sed 's/digits(v, start)/true/' "$src" >"$decimal"
        reject_mutation js 'Integer fields reject decimals and exponent notation' \
            "${law[@]}" --bindings "$decimal"
        local extraField="$work/object-extra.rs.wvl"
        sed 's/start)) == count(o)/start)) >= 0/' "$src" >"$extraField"
        reject_mutation js 'Closed records reject unknown or repeated keys' \
            "${law[@]}" --bindings "$extraField"
        "$wvl" web ObjectProbe "$@" "$src" "$test.rs.wvl" -o "$web"
    elif [[ "$module" == JsonDecoder ]]; then
        local extra="$work/decoder-budget.rs.wvl"
        sed 's/pos - start >= Boundary_maximum(b)/pos - start > Boundary_maximum(b)/' "$src" >"$extra"
        reject_mutation js 'Limits count exactly the encoded value' \
            "${law[@]}" --bindings "$extra"
        "$wvl" web DecoderProbe "$@" "$src" "$test.rs.wvl" -o "$web"
    elif [[ "$module" == JsonFormat ]]; then
        local lost="$work/lost.rs.wvl"
        sed 's/if !Style_pretty(style)/if true/' "$src" >"$lost"
        reject_mutation js 'Indentation preserves final whitespace and prefixes nested lines' \
            "${law[@]}" --bindings "$lost"
        "$wvl" web JsonProbe "$@" "$src" "$test.rs.wvl" -o "$web"
    elif [[ "$module" == Png ]]; then
        local ties="$work/ties.rs.wvl" corrupt="$work/corrupt.rs.wvl"
        sed 's/x <= z/x < z/' "$src" >"$ties"
        reject_mutation js 'Paeth ties prefer left then above before the corner' \
            "${law[@]}" --bindings "$ties"
        sed 's/!checksum(v, 8, 13)/false/' "$src" >"$corrupt"
        reject_mutation js 'A changed IHDR checksum is refused' \
            "${law[@]}" --bindings "$corrupt"
        "$wvl" web PngProbe "$@" "$src" "$test.rs.wvl" -o "$web"
    elif [[ "$module" == GzipWriter ]]; then
        local extra="$work/short-gzip.rs.wvl"
        sed 's/n <= maxBytes/n < maxBytes/' "$src" >"$extra"
        reject_mutation js 'The writer needs its entire budget and a valid window' \
            "${law[@]}" --bindings "$extra"
        "$wvl" web GzipProbe "$@" "$src" "$test.rs.wvl" -o "$web"
    elif [[ "$module" == Zlib ]]; then
        local old="$work/old-checksum.rs.wvl" dictionary="$work/dictionary.rs.wvl"
        sed 's/fold(v, 0, View_length(v), previous)/fold(v, 0, View_length(v), if View_length(v) == 0 { previous } else { 1 })/' "$src" >"$old"
        reject_mutation js 'Adler resumes at the previous checksum' \
            "${law[@]}" --bindings "$old"
        sed 's/octet(v, 1) % 64 < 32/true/' "$src" >"$dictionary"
        reject_mutation js 'Dictionary headers and smaller windows are refused' \
            "${law[@]}" --bindings "$dictionary"
        "$wvl" web ZlibProbe "$@" "$src" "$test.rs.wvl" -o "$web"
        local bypass="$work/history.rs.wvl"
        sed 's/d > Stream_history(s)/false/' "$2" >"$bypass"
        "$wvl" web ZlibProbe "$1" "$bypass" "$src" "$test.rs.wvl" -o "$work/bypass.mjs"
        if "$work/oracle" zlib | node "$d/compare.mjs" "$work/bypass.mjs" Zlib >"$work/failed" 2>&1; then
            echo 'Ignored zlib window was not detected' >&2
            exit 1
        fi
        grep -Fq '["overreach",true' "$work/failed" || {
            head -c 600 "$work/failed" >&2
            exit 1
        }
        echo 'Zlib distance bypass refused'
    elif [[ "$module" == TarWriter ]]; then
        local duplicate="$work/tar-duplicate.rs.wvl"
        sed 's/Names_has(Plan_names(p), key)/false/' "$src" >"$duplicate"
        reject_mutation js 'Different data and modes cannot excuse duplicate keys' \
            "${law[@]}" --bindings "$duplicate"
        "$wvl" web TarBuildProbe "$@" "$src" "$test.rs.wvl" -o "$web"
    elif [[ "$module" == Tar ]]; then
        local ignored="$work/ignored.rs.wvl"
        sed 's/field(v, 148, 8) == headerChecksum(v)/true/' "$src" >"$ignored"
        reject_mutation js 'A changed checksum invalidates the header' \
            "${law[@]}" --bindings "$ignored"
        "$wvl" web TarProbe "$@" "$src" "$test.rs.wvl" -o "$web"
    else
        "$wvl" web "$module" "$@" "$src" -o "$web"
    fi
    local callbacks=
    if [[ "$module" == TextOrder ]]; then
        callbacks="$work/compare.mjs"
        "$wvl" web OrderChecks "$@" "$src" "$test.rs.wvl" -o "$callbacks"
        go run "$test/scale.go" "${WVL_LIBRARY_TEXT_SIZE:-8192}" | \
            node --stack-size=256 "$test/scale.mjs" "$web" "$callbacks"
    fi
    local hex=
    if [[ "$module" == BinaryVarint ]]; then hex="$work/binary_hex.mjs"; fi
    "$work/oracle" "$name" | node "$d/compare.mjs" "$web" "$module" "$callbacks" "$hex"
    local targets=${WVL_LIBRARY_TARGETS:-"js ts go jvm clr beam"}
    case "$module" in
        TextList*|TextSlice|TextOrder|IntOrder|Csv|BinaryVarint|PcgBinary|BinaryFixed|ByteView|Utf8Bytes|RangeCursor|BinaryHex|BinaryBase64) targets=js ;;
        Bufio|ReadBlock|SectionReader|CopyPlan|Archive|Tar|TarWriter|JsonFormat|FileGlob|ContentType|UrlQuery|LocalRoute|HttpHeaders|HttpRoutes|JsonObject|JsonDecoder|JsonMarshal|StructuredLog|GzipWriter|Zlib|Png|HttpProblem|MediaType|ProblemRead|SqlScan) targets=js ;;
    esac
    if [[ "$module" == PortableBits || "$module" == WordArithmetic || "$module" == VarintWord || "$module" == IntRange || "$module" == Duration || "$module" == Calendar || "$module" == Pcg || "$module" == WideArithmetic ]]; then
        targets=${WVL_LIBRARY_TARGETS:-"js ts go jvm clr beam wasm"}
        if [[ -n ${WVL_AMD64_IMAGE:-} && -z ${WVL_LIBRARY_TARGETS:-} ]]; then
            targets+=" arm64-macos x86_64-linux"
        fi
    fi
    if [[ "$module" == PortableBits ]]; then
        sed 's/import PortableBits/import GoBits/' "$test.rs.wvl" >"$work/go_bits.rs.wvl"
        [[ $("$wvl" run --target go stdlib/go/bits.rs.wvl "$work/go_bits.rs.wvl") == 42 ]]
        echo 'GoBits import control passed'
    fi
    for target in $targets; do
        if [[ $("$wvl" run --target "$target" "$@" "$src" "$test.rs.wvl") != 42 ]]; then
            echo "$name failed on $target" >&2
            exit 1
        fi
        echo "$module $target passed"
        if [[ ${WVL_LIBRARY_PROFILE_LAWS:-0} == 1 && "$target" != js ]]; then
            echo "Checking $module laws on $target"
            "${law[@]}" --bindings "$src" --target "$target"
            if [[ "$module" == PortableBits || "$module" == TextSearch ]]; then
                reject_mutation "$target" "$reason" "${law[@]}" --bindings "$mutant"
            fi
        fi
    done
    printf '%s\n' "$module" >>"$work/verified"
}

# Natural Earth uses the CopyFile entry both in isolation and after
# the stream tests in the default run.
copySources=(stdlib/io/{copy,grant_copy}.rs.wvl stdlib/text/strconv.rs.wvl)
build_copy() {
    mkdir -p "$work/copy-grants"
    "$wvl" build --target js --entry "CopyFile.$1" "${copySources[@]}" \
        "$d/io/copy_file.rs.wvl" -o "$work/copy-grants/$1.cjs"
}

if library_group text; then
verify text search TextSearch 's/code < 65536/code < 200000/' \
    'The UTF-8 boundary map rejects continuation bytes'
verify text replace TextReplace 's/k > text_len(s)/k >= text_len(s)/' \
    'Empty patterns include the final boundary' stdlib/text/search.rs.wvl
for entry in negative overflow; do
    if "$wvl" run --target js --entry "ReplaceChecks.$entry" \
        stdlib/text/{search,replace}.rs.wvl "$d/text/replace.rs.wvl" \
        >"$work/failed" 2>&1; then
        echo "Unexpected success for $entry" >&2
        exit 1
    fi
    grep -q 'requires failed' "$work/failed" || { cat "$work/failed" >&2; exit 1; }
done
verify text strconv Strconv 's/-d < limit % base/-d <= limit % base/' \
    'A leading sign is accepted only for signed integers'
if "$wvl" run --target js --entry ConversionChecks.invalid \
    stdlib/text/strconv.rs.wvl "$d/text/strconv.rs.wvl" >"$work/failed" 2>&1; then
    echo 'Unexpected success for invalid output radix' >&2
    exit 1
fi
grep -q 'requires failed' "$work/failed" || { cat "$work/failed" >&2; exit 1; }
verify path slash SlashPath 's/components(name)/components(clean(name))/' \
    'Filesystem names are checked before cleaning' stdlib/text/search.rs.wvl
verify encoding escaped EscapedText 's/query \&\& c == 32/query \&\& c == 33/' \
    'A plus is only a space in query mode' stdlib/text/search.rs.wvl
verify text parts TextParts 's/^            text_len(s)$/            text_len(s) + 1/' \
    'Empty separators split scalars without boundary fields' stdlib/text/{search,replace}.rs.wvl
verify text list TextList 's/repeat(s, n)/repeat(s, n + 1)/' \
    'List operations preserve empty pieces and their order' stdlib/text/{search,replace,parts}.rs.wvl
if "$wvl" run --target js --entry ListChecks.invalid \
    stdlib/text/{search,replace,parts,list}.rs.wvl "$d/text/list.rs.wvl" \
    >"$work/failed" 2>&1; then
    echo 'Unexpected success for negative repetition' >&2
    exit 1
fi
grep -q 'requires failed' "$work/failed" || { cat "$work/failed" >&2; exit 1; }
go run "$d/generate/case.go" >"$work/case_data.rs.wvl"
"$wvl" format "$work/case_data.rs.wvl"
cmp "$work/case_data.rs.wvl" stdlib/text/case_data.rs.wvl
verify text case TextCase 's/point(titleRows(), c)/point(upperRows(), c)/' \
    'Uppercase and titlecase follow simple mappings' stdlib/text/case_data.rs.wvl
verify text list_case TextListCase 's/mapped(xs, capitalize)/mapped(xs, toUpper)/' \
    'Capitalize each preserves the remainder of each item' stdlib/text/{search,replace,parts,list,case_data,case}.rs.wvl
bash "$d/text/pipeline/check.sh" "$wvl"
verify text quote TextQuote 's/isGraphic(c)/isPrint(c)/' \
    'Graphic and printable have different space rules' stdlib/text/{search,case_data,case}.rs.wvl
verify text unquote TextUnquote 's/c > 255/c > 254/' \
    'UTF-8 is validated after combining byte escapes' stdlib/text/{search,case_data,case,quote}.rs.wvl stdlib/encoding/escaped.rs.wvl
fi # library_group

if library_group scalar; then
verify math wide WideArithmetic 's/Sum64(a, b, Carry64(x, y, 0))/Sum64(a, b, 0)/' \
    'Low-word carry and borrow propagate across the boundary' stdlib/math/words.rs.wvl
verify math pcg Pcg 's/-2696494805208442699/-2696494805208442698/' \
    'Seed order and output permutation agree with Go' stdlib/math/{words,wide}.rs.wvl
if "$wvl" run --target js --entry PcgProbe.invalidStep stdlib/math/{words,wide,pcg}.rs.wvl \
    "$d/math/pcg.rs.wvl" >"$work/failed" 2>&1; then
    echo 'Negative PCG advance accepted' >&2
    exit 1
fi
grep -q 'requires failed' "$work/failed"
verify math pcg_binary PcgBinary 's/i64be(v, 4)/i64be(v, 12)/' \
    'A checkpoint restores high then low in big endian order' stdlib/encoding/{byte_view,fixed}.rs.wvl
bash "$d/math/pcg/check.sh" "$wvl"
verify time calendar Calendar 's/y % 400 == 0/false/' \
    'Century years need a four hundred year boundary'
verify time rfc3339 Rfc3339 's/ - offset(s, zone(s))/ + offset(s, zone(s))/' \
    'The local offset is subtracted to obtain UTC seconds' \
    stdlib/time/calendar.rs.wvl stdlib/text/strconv.rs.wvl
verify time duration Duration 's/if near < far/if near <= far/' \
    'An exact tie moves away from zero'
verify time duration_text DurationText 's/workerTimeoutMs(parseExact(s, -1))/0/' \
    'Timer text cannot silently disable a worker deadline' \
    stdlib/text/strconv.rs.wvl stdlib/time/duration.rs.wvl
bash "$d/time/worker.sh" "$wvl"
verify math range IntRange 's/i < count/i <= count/' \
    'The stop is exclusive in both directions'
for entry in zeroStep tooLong pastEnd negative; do
    if "$wvl" run --target js --entry "RangeChecks.$entry" \
        stdlib/math/range.rs.wvl "$d/math/range.rs.wvl" \
        >"$work/failed" 2>&1; then
        echo "Unexpected success for $entry" >&2
        exit 1
    fi
    grep -q 'requires failed' "$work/failed" || { cat "$work/failed" >&2; exit 1; }
done
verify math cursor RangeCursor 's/Cursor_offset(c) + 1/Cursor_offset(c) + 0/' \
    'Advance returns the next position in the requested direction' stdlib/math/range.rs.wvl
for entry in exhausted zero; do
    if "$wvl" run --target js --entry "CursorChecks.$entry" \
        stdlib/math/{range,cursor}.rs.wvl "$d/math/cursor.rs.wvl" \
        >"$work/failed" 2>&1; then
        echo "Unexpected success for $entry" >&2
        exit 1
    fi
    grep -q 'requires failed' "$work/failed" || { cat "$work/failed" >&2; exit 1; }
done
verify math varword VarintWord 's/even + 1/even + 0/' \
    'Signed encodings interleave negative and positive values'
for entry in tooWide tooFar overlap; do
    if "$wvl" run --target js --entry "GroupChecks.$entry" \
        stdlib/math/varword.rs.wvl "$d/math/varword.rs.wvl" \
        >"$work/failed" 2>&1; then
        echo "Unexpected success for $entry" >&2
        exit 1
    fi
    grep -q 'requires failed' "$work/failed" || { cat "$work/failed" >&2; exit 1; }
done
bash "$d/math/vectors/check.sh" "$wvl"
verify math int_order IntOrder 's/Ints_get(xs, mid) < target/Ints_get(xs, mid) <= target/' \
    'Lower and upper bounds enclose every copy of a repeated value'
for entry in unsorted negative; do
    if "$wvl" run --target js --entry "IntOrderProbe.$entry" stdlib/math/int_order.rs.wvl \
        "$d/math/int_order.rs.wvl" >"$work/failed" 2>&1; then
        echo "Accepted IntOrderProbe.$entry" >&2
        exit 1
    fi
    grep -q 'requires failed' "$work/failed" || { cat "$work/failed" >&2; exit 1; }
done
verify math bits PortableBits 's/4611686018427387904/0/' \
    'The sign bit belongs to the unsigned pattern'
verify math words WordArithmetic 's/r < 0 || !smaller/!smaller/' \
    'Wide division preserves the bit above the accumulator'
for entry in carryError borrowError quotientOverflow quotientZero narrowZero remainderZero; do
    if "$wvl" run --target js --entry "WordChecks.$entry" \
        stdlib/math/words.rs.wvl "$d/math/words.rs.wvl" \
        >"$work/failed" 2>&1; then
        echo "Unexpected success for $entry" >&2
        exit 1
    fi
    grep -q 'requires failed' "$work/failed" || { cat "$work/failed" >&2; exit 1; }
done
fi # library_group

if library_group streams; then
verify encoding base64 Base64 's/strict && extra/false/' \
    'Strict mode checks unused bits' stdlib/text/search.rs.wvl stdlib/encoding/escaped.rs.wvl
verify path match SlashMatch 's/c != 47/true/' \
    'Stars and question marks cannot consume a slash' stdlib/text/search.rs.wvl
verify path glob FileGlob 's/s != "\.\." \&\& index(s/true \&\& index(s/' \
    'The prefix cannot escape the directory' stdlib/text/search.rs.wvl stdlib/path/match.rs.wvl
bash "$d/path/glob/check.sh" "$wvl"
verify text float FloatParse 's/tail || keep % 2/keep % 2/' \
    'Binary64 ties round to the nearest even significand' stdlib/text/{search,strconv}.rs.wvl
verify io copy CopyPlan 's/sent < received/sent < 0/' \
    'A short write credits only the accepted bytes'
for entry in completed tooMany; do
    if "$wvl" run --target js --entry "CopyChecks.$entry" \
        stdlib/io/copy.rs.wvl "$d/io/copy.rs.wvl" >"$work/failed" 2>&1; then
        echo "Invalid copy progress accepted" >&2
        exit 1
    fi
    grep -q 'requires failed' "$work/failed" || { cat "$work/failed" >&2; exit 1; }
done
"$wvl" format --check stdlib/io/grant_copy.rs.wvl "$d/io/copy_file.rs.wvl"
for entry in main probe zero; do build_copy "$entry"; done
go run "$d/io/copy/check.go" "$work/copy-grants"
for action in 'close_reader(src)' 'revoke_writer(dst)'; do
    sed "s/let result = copyN/let retired = $action; let result = copyN/" \
        "$d/io/copy_file.rs.wvl" >"$work/closed.rs.wvl"
    if "$wvl" build --target js --entry CopyFile.main "${copySources[@]}" \
        "$work/closed.rs.wvl" -o "$work/bad.cjs" >"$work/failed" 2>&1; then
        echo 'Copy accepted stale grants' >&2
        exit 1
    fi
    grep -q 'closed or revoked' "$work/failed" || { cat "$work/failed" >&2; exit 1; }
    test ! -e "$work/bad.cjs"
done
verify io section SectionReader 's/if indexed$/if false/' \
    'Only sequential reads move the cursor' stdlib/encoding/byte_view.rs.wvl
for entry in negative broken; do
    if "$wvl" run --target js --entry "SectionChecks.$entry" \
        stdlib/encoding/byte_view.rs.wvl stdlib/io/section.rs.wvl \
        "$d/io/section.rs.wvl" >"$work/failed" 2>&1; then
        echo "Invalid section operation accepted" >&2
        exit 1
    fi
    grep -q 'requires failed' "$work/failed" || { cat "$work/failed" >&2; exit 1; }
done
verify io read ReadBlock 's/if need > capacity/if need >= capacity/' \
    'An empty request succeeds without taking available data'
"$wvl" format --check stdlib/io/file.rs.wvl "$d/io/windows.rs.wvl"
mkdir "$work/windows"
for entry in main outside large; do
    "$wvl" build --target js --entry "WindowProbe.$entry" \
        stdlib/io/{read,grant_read,file}.rs.wvl "$d/io/windows.rs.wvl" \
        -o "$work/windows/$entry.cjs"
done
go run "$d/io/windows/check.go" "$work/windows"
sed 's/let a = sample/let revoked = revoke_directory(d); let a = sample/' \
    "$d/io/windows.rs.wvl" >"$work/revoked.rs.wvl"
if "$wvl" build --target js --entry WindowProbe.main stdlib/io/{read,grant_read,file}.rs.wvl \
    "$work/revoked.rs.wvl" -o "$work/bad.cjs" >"$work/failed" 2>&1; then
    echo 'Read accepted a revoked directory' >&2
    exit 1
fi
grep -q 'closed or revoked' "$work/failed" || { cat "$work/failed" >&2; exit 1; }
test ! -e "$work/bad.cjs"
verify io bufio Bufio '/^fn dropCR(/,/^}/s/== 13/== 14/g' \
    'A newline consumes the optional carriage return'
"$wvl" format --check stdlib/io/lines.rs.wvl "$d/io/granted.rs.wvl"
scan=("$wvl" build --target js --entry ScanFile.main stdlib/io/{bufio,lines}.rs.wvl)
"${scan[@]}" "$d/io/granted.rs.wvl" -o "$work/scan.cjs"
"$wvl" format --check stdlib/io/grant_read.rs.wvl "$d/io/blocks.rs.wvl"
blocks=("$wvl" build --target js --entry ProbeBlocks.main stdlib/io/{read,grant_read}.rs.wvl)
"${blocks[@]}" "$d/io/blocks.rs.wvl" -o "$work/blocks.cjs"
for entry in asBytes asText; do
    "$wvl" build --target js --entry "ScanFile.$entry" stdlib/io/{bufio,lines}.rs.wvl \
        "$d/io/granted.rs.wvl" -o "$work/$entry.cjs"
done
(
    cd "$work"
    # Byte callbacks can carry arbitrary bytes. Text callbacks reject
    # malformed UTF-8 before invoking a visitor and restore both grants.
    printf '\377\n' >bad-line
    echo '{"version":1,"readers":{"input":"bad-line"},"writers":{"output":"message"}}' >invalid.json
    if node asText.cjs --grants invalid.json --audit-grants >out 2>failure; then
        echo 'Malformed text was delivered to a visitor' >&2
        exit 1
    fi
    grep -q 'invalid UTF-8' failure
    test ! -s message
    tail -1 failure | node -e 'require("node:assert/strict").deepEqual(JSON.parse(require("node:fs").readFileSync(0,"utf8")),
        {schema:"wavelet.grants.audit.1",opened:2,closed:2,automatic:2,reads:1,writes:0,launched:0,active:0})'
)
programs=("$work"/{scan,blocks,asBytes,asText}.cjs)
if [[ -n ${WVL_LIBRARY_XGO_LINES:-} ]]; then
    mkdir -p "$work/lines-ref/osx"
    cp "$WVL_LIBRARY_XGO_LINES" "$work/lines-ref/osx/osx.go"
    cp "$d/io/granted.go" "$d/xgo/lines/check.go" "$work/lines-ref/"
    (
        cd "$work/lines-ref"
        shasum -a 256 -c - <<'SUM' >&2 || exit 1
941c9f281a5333d9a3d86db0fb720cb737ecdd8351e48bb69b3831b9216496bc  osx/osx.go
SUM
        go mod init github.com/qiniu/x
        go run . "${programs[@]}"
    )
else
    go run "$d/io/granted.go" "${programs[@]}"
fi
for action in close revoke; do
    sed "s/let stop = forEach/let retired = ${action}_reader(r); let stop = forEach/" \
        "$d/io/granted.rs.wvl" >"$work/early.rs.wvl"
    if "${scan[@]}" "$work/early.rs.wvl" -o "$work/bad.cjs" >"$work/failed" 2>&1; then
        echo "Scanner accepted a reader after $action" >&2
        exit 1
    fi
    grep -q 'closed or revoked' "$work/failed" || { cat "$work/failed" >&2; exit 1; }
    test ! -e "$work/bad.cjs"
    sed "s/let a = emit/let retired = ${action}_reader(r); let a = emit/" \
        "$d/io/blocks.rs.wvl" >"$work/early.rs.wvl"
    if "${blocks[@]}" "$work/early.rs.wvl" -o "$work/bad.cjs" >"$work/failed" 2>&1; then
        echo "Block read accepted a reader after $action" >&2
        exit 1
    fi
    grep -q 'closed or revoked' "$work/failed" || { cat "$work/failed" >&2; exit 1; }
    test ! -e "$work/bad.cjs"
done
fi # library_group

if library_group archives; then
verify encoding utf8 Utf8Bytes 's/Decoded(65533, 1)/Decoded(65533, 0)/' \
    'Malformed input consumes exactly one byte' stdlib/encoding/byte_view.rs.wvl
if "$wvl" run --target js --entry Utf8Checks.malformed \
    stdlib/encoding/{byte_view,utf8}.rs.wvl "$d/encoding/utf8.rs.wvl" >"$work/failed" 2>&1; then
    echo 'UTF-8 reader accepted an invalid byte window' >&2
    exit 1
fi
grep -q 'requires failed' "$work/failed" || { cat "$work/failed" >&2; exit 1; }
if [[ ${2:-} == --utf8 ]]; then
    [[ $(cat "$work/verified") == Utf8Bytes ]]
    echo 'Library focus Utf8Bytes verified'
    exit 0
fi
verify encoding archive Archive 's/w(span, first + 4) == packed/true/' \
    'A descriptor cannot substitute different member sizes' stdlib/encoding/byte_view.rs.wvl
[[ $("$wvl" run --target js stdlib/encoding/{byte_view,archive}.rs.wvl \
    tests/encoding/archive.rs.wvl) == 42 ]]
bundle() {
    "$wvl" build --target js --entry "LibraryBundle.$1" \
        stdlib/encoding/{byte_view,archive}.rs.wvl stdlib/io/{read,grant_read}.rs.wvl \
        "$d/encoding/bundle.rs.wvl" -o "$work/bundle-$1.cjs"
}
"$wvl" format --check "$d/encoding/bundle.rs.wvl"
go build -o "$work/inspect" "$d/encoding/bundle.go"
"$wvl" format --check "$d/encoding/checksums.rs.wvl"
"$wvl" build --target js --entry ChecksumStream.main stdlib/text/strconv.rs.wvl \
    stdlib/encoding/{byte_view,archive}.rs.wvl stdlib/io/{read,grant_read}.rs.wvl \
    "$d/encoding/checksums.rs.wvl" -o "$work/checksums.cjs"
checksum() {
    printf '{"version":1,"readers":{"stream":"%s"}}\n' "$1" >checksum.json
    local expected
    if [[ $# == 2 ]]; then expected=$2; else expected=$(./inspect "$1"); fi
    [[ $(node checksums.cjs --grants checksum.json --audit-grants 2>stats) == "$expected" ]]
    node -e 'const a=JSON.parse(require("node:fs").readFileSync("stats","utf8"))
        if(a.active || a.automatic || a.opened!==1 || a.closed!==1) process.exit(1)'
    echo "CRC32 $1 checked $expected"
}
bundle main
mkdir "$work/catalog"
catalog=(go-stdlib.txt go-references.tsv xgo-coverage.tsv xgo-methods.tsv xgo-other.tsv)
for input in "${catalog[@]}"; do cp "docs/beta13/$input" "$work/catalog/"; done
(
    cd "$work"
    echo '{"version":1,"directories":{"source":"catalog"},"writers":{"destination":"catalog.zip"}}' >bundle.json
    [[ $(node bundle-main.cjs --grants bundle.json) == saved ]]
    ./inspect catalog.zip catalog "${catalog[@]}"
    checksum catalog.zip
    for size in 0 4096 4097 120000; do
        if ((size)); then head -c "$size" /dev/zero >"input-$size"; else : >"input-0"; fi
        checksum "input-$size"
    done
    head -c 120001 /dev/zero >oversized
    checksum oversized 'input too long'
    mv catalog.zip reference.zip
    [[ $(node bundle-main.cjs --grants bundle.json) == saved ]]
    cmp reference.zip catalog.zip
    mv catalog.zip repeat.zip
    head -c 100001 /dev/zero >catalog/xgo-other.tsv
    [[ $(node bundle-main.cjs --grants bundle.json --audit-grants 2>audit) == 'invalid ZIP member' ]]
    node -e 'const a=JSON.parse(require("node:fs").readFileSync("audit","utf8"))
        if(a.active || a.automatic || a.writes || a.opened!==5 || a.closed!==5) process.exit(1)'
    [[ ! -e catalog.zip ]]
)
verify encoding json_format JsonFormat 's/n > Write_room(w)/n > Write_room(w) + 1/' \
    'The output budget counts the four bytes of a scalar' stdlib/encoding/{byte_view,json_stream}.rs.wvl
bash "$d/encoding/json_lines/check.sh" "$wvl" "$work/oracle"
verify compress zlib Zlib 's/n + 65534/n + 65535/' \
    'Stored blocks split immediately after 65535 bytes' \
    stdlib/encoding/{byte_view,archive}.rs.wvl
go run "$d/compress/zlib/check.go" "$work/zlib.mjs"
verify compress gzip GzipWriter 's/z + 12 + field/z + 11 + field/' \
    'Empty and complete stored blocks include the gzip wrapper' stdlib/encoding/{byte_view,archive,fixed}.rs.wvl stdlib/compress/zlib.rs.wvl
if [[ ${WVL_LIBRARY_GZIP_LARGE:-0} == 1 ]]; then
    node "$d/compress/gzip/maximum.mjs" "$work/gzip.mjs" "$work"
    go run "$d/encoding/gzip/check.go" stored "$work/full.gz" "$work/full.raw"
fi
verify image png Png 's/w \* h \* c + h > 1048576/w * h * c > 1048576/' \
    'Each row reserves one filter byte in the size bound' \
    stdlib/encoding/{byte_view,archive}.rs.wvl stdlib/compress/zlib.rs.wvl
go run "$d/image/png/check.go" "$work/png.mjs"
verify encoding tar Tar 's/n > Scan_budget(s)/false/' \
    'Both member and payload budgets are enforced' stdlib/encoding/{byte_view,archive}.rs.wvl
verify encoding tar_writer TarWriter 's/n <= maxBytes/n < maxBytes/' \
    'The exact output budget includes all payload padding' stdlib/encoding/{byte_view,archive,tar}.rs.wvl
node "$d/encoding/tar_writer/limits.mjs" "$work/tar_writer.mjs"
bash "$d/encoding/gzip/check.sh" "$wvl"
verify encoding byte_view ByteView 's/word(v, i, 4, false, false)/word(v, i, 4, false, true)/' \
    'Big endian reads start at the most significant byte'
if "$wvl" run --target js --entry EndianChecks.invalidComparison \
    stdlib/encoding/byte_view.rs.wvl "$d/encoding/byte_view.rs.wvl" >"$work/failed" 2>&1; then
    echo 'Invalid byte view accepted for comparison' >&2
    exit 1
fi
grep -q 'requires failed' "$work/failed" || { cat "$work/failed" >&2; exit 1; }
"$work/oracle" source_lines | node "$d/compare.mjs" "$work/byte_view.mjs" ByteView \
    | sed 's/Go comparisons passed/FlatRun line positions matched/'
[[ $("$wvl" run --target js stdlib/encoding/{byte_view,shapefile}.rs.wvl \
    tests/encoding/shapefile.rs.wvl) == 42 ]]
"$wvl" format --check "$d"/encoding/{land,land_windows,shape_index}.rs.wvl
[[ $("$wvl" run --target js stdlib/encoding/{byte_view,shapefile}.rs.wvl \
    stdlib/io/section.rs.wvl "$d/encoding/shape_index.rs.wvl") == 42 ]]
if [[ -n ${WVL_LIBRARY_LAND:-} ]]; then
    [[ -s "$work/copy-grants/main.cjs" ]] || build_copy main
    bundle land
    "$wvl" build --target js --entry LandShape.main stdlib/text/strconv.rs.wvl \
        stdlib/encoding/{byte_view,archive,shapefile}.rs.wvl \
        stdlib/io/{read,grant_read,section}.rs.wvl "$d"/encoding/{shape_index,land}.rs.wvl \
        -o "$work/land.cjs"
    "$wvl" build --target js --entry LandWindows.main stdlib/text/strconv.rs.wvl \
        stdlib/io/{read,grant_read,file}.rs.wvl stdlib/encoding/byte_view.rs.wvl \
        "$d/encoding/land_windows.rs.wvl" -o "$work/land_windows.cjs"
    cp "$WVL_LIBRARY_LAND" "$work/land.zip"
    (
        cd "$work"
        shasum -a 256 -c - <<'SUM'
1926c621afd6ac67c3f36639bb1236134a48d82226dc675d3e3df53d02d2a3de  land.zip
SUM
        echo '{"version":1,"readers":{"land":"land.zip"}}' >grants.json
        counts=$(node --stack-size=4000 land.cjs --grants grants.json)
        echo "Natural Earth records, parts, vertices = $counts"
        [[ $counts == '127 128 5143' ]]
        mkdir map
        for suffix in shx shp; do
            unzip -p land.zip "ne_110m_land.$suffix" >"map/ne_110m_land.$suffix"
        done
        echo '{"version":1,"directories":{"source":"map"},"writers":{"destination":"map.zip"}}' >pair.json
        [[ $(node bundle-land.cjs --grants pair.json) == saved ]]
        ./inspect map.zip map ne_110m_land.shp ne_110m_land.shx
        checksum map.zip
        echo '{"version":1,"directories":{"map":"map"}}' >map.json
        points=$(node land_windows.cjs --grants map.json --audit-grants 2>stats)
        echo "Natural Earth records 127, 1 and 64 have $points vertices"
        [[ $points == '132 13 9' ]]
        node -e 'require("node:assert/strict").deepEqual(JSON.parse(require("node:fs").readFileSync("stats","utf8")),
            {schema:"wavelet.grants.audit.1",opened:6,closed:6,automatic:0,reads:13,writes:0,launched:0,active:0})'
        echo '{"version":1,"readers":{"source":"map/ne_110m_land.shp"},"writers":{"destination":"short.shp"}}' >cut.json
        [[ $(node copy-grants/main.cjs --grants cut.json) == '87370/' ]]
        mv short.shp map/ne_110m_land.shp
        [[ $(node land_windows.cjs --grants map.json) == '-1 13 9' ]]
        head -c 100001 /dev/zero >land.zip
        [[ $(node land.cjs --grants grants.json) == 'input too long' ]]
    )
fi
fi # library_group

if library_group binary; then
verify encoding binary_hex BinaryHex 's/b - 55/b - 56/' \
    'Capital letters decode to the same nibbles' stdlib/encoding/byte_view.rs.wvl
if "$wvl" run --target js --entry HexProbe.malformed \
    stdlib/encoding/{byte_view,binary_hex}.rs.wvl "$d/encoding/binary_hex.rs.wvl" \
    >"$work/failed" 2>&1; then
    echo 'Malformed transport data was accepted' >&2
    exit 1
fi
grep -q 'requires failed' "$work/failed" || { cat "$work/failed" >&2; exit 1; }
verify encoding fixed BinaryFixed 's/if little/if !little/' \
    'Wire order distinguishes little and big endian' stdlib/encoding/byte_view.rs.wvl
for entry in short invalidWidth negative pastEnd; do
    if "$wvl" run --target js --entry "FixedProbe.$entry" \
        stdlib/encoding/{byte_view,fixed}.rs.wvl "$d/encoding/fixed.rs.wvl" >"$work/failed" 2>&1; then
        echo "Unexpected success for $entry" >&2
        exit 1
    fi
    grep -q 'requires failed' "$work/failed" || { cat "$work/failed" >&2; exit 1; }
done
verify encoding varint BinaryVarint 's/i == 9 && b > 1/i == 9 \&\& b > 0/' \
    'The high bit survives an exact ten byte word' stdlib/math/varword.rs.wvl stdlib/encoding/byte_view.rs.wvl
for entry in broken outside; do
    if "$wvl" run --target js --entry "BinaryChecks.$entry" \
        stdlib/math/varword.rs.wvl stdlib/encoding/{byte_view,varint}.rs.wvl \
        "$d/encoding/varint.rs.wvl" >"$work/failed" 2>&1; then
        echo "Unexpected success for $entry" >&2
        exit 1
    fi
    grep -q 'requires failed' "$work/failed" || { cat "$work/failed" >&2; exit 1; }
done
if [[ " ${WVL_LIBRARY_TARGETS:-wasm} " == *" wasm "* ]]; then
    "$wvl" format --check "$d/encoding/wasm.rs.wvl"
    "$wvl" web WasmLengths stdlib/math/varword.rs.wvl \
        stdlib/encoding/{byte_view,varint,binary_hex}.rs.wvl "$d/encoding/wasm.rs.wvl" \
        -o "$work/lengths.mjs"
    for fixture in bits varword; do
        "$wvl" build --target wasm "stdlib/math/$fixture.rs.wvl" \
            "$d/math/$fixture.rs.wvl" -o "$work/$fixture.wasm"
    done
    node "$d/wasm.mjs" "$work/lengths.mjs" "$work/bits.wasm" "$work/varword.wasm"
fi
verify encoding binary_base64 BinaryBase64 's/Scheme_strict(m)/false/' \
    'Unused final bits require relaxed decoding' stdlib/encoding/byte_view.rs.wvl
"$wvl" format --check "$d/encoding/binary_page.rs.wvl"
asset=tools/npm/lawspec/package.json
if [[ -s "$work/bits.wasm" ]]; then asset="$work/bits.wasm"; fi
"$wvl" page BinaryPage stdlib/encoding/{byte_view,binary_base64}.rs.wvl \
    "$d/encoding/binary_page.rs.wvl" --embed "/payload.bin=$asset" -o "$work/bytes.html"
WVL_CHECK_PAGE="$work/bytes.html" WVL_CHECK_ASSET="$asset" "$work/oracle" page64 \
    | node "$d/compare.mjs" "$work/binary_base64.mjs" BinaryBase64 \
    | sed 's/Go comparisons passed/compiled page and asset checks passed/'
if [[ ${WVL_LIBRARY_BROWSER:-0} == 1 ]]; then
    "$wvl" test-page "$work/bytes.html" --offline --expect 'Binary asset passed' \
        --screenshot "$work/page.png"
fi
verify net content_type ContentType 's/i != 12/true/' \
    'An MP4 version field is not a brand' stdlib/encoding/byte_view.rs.wvl
bash "$d/net/check.sh" "$wvl" "$work"
fi # library_group

if library_group service; then
verify net headers HttpHeaders 's/char_of(n - 32)/char_of(n)/' \
    'Each hyphen starts a new word' stdlib/text/search.rs.wvl
if [[ ${2:-} == --headers ]]; then
    [[ $(cat "$work/verified") == HttpHeaders ]]
    echo 'Library focus HttpHeaders verified'
    exit 0
fi
verify net query UrlQuery 's/sorted(Query_names(q))/Query_names(q)/' \
    'Encoding sorts keys without reordering duplicate values' \
    stdlib/text/{search,replace,parts,list,order}.rs.wvl stdlib/encoding/escaped.rs.wvl
bash "$d/net/routes/check.sh" "$wvl" "$work"
bash "$d/encoding/json_decoder/check.sh" "$wvl" "$work/router-live" "$work/replayed.ndjson" "$work/replayed-typed.ndjson"
bash "$d/log/grant/check.sh" "$wvl" "$work/replayed.ndjson" "$work/replayed-typed.ndjson"
verify net local_route LocalRoute 's/b != 47/true/' \
    'Escaped separators cannot change a route boundary' \
    stdlib/text/{search,replace,parts,list,order}.rs.wvl stdlib/encoding/escaped.rs.wvl \
    stdlib/path/slash.rs.wvl stdlib/net/query.rs.wvl
"$work/oracle" local_route | node "$d/net/whatwg.mjs"
verify net routes HttpRoutes 's/subset(x, y) == subset(y, x)/false/' \
    'Incomparable patterns fail in either order' \
    stdlib/text/{search,replace,parts,list,order}.rs.wvl stdlib/encoding/escaped.rs.wvl \
    stdlib/path/slash.rs.wvl stdlib/net/{query,local_route}.rs.wvl
verify encoding json_decoder JsonDecoder 's/with_Boundary_phase(b, End())/take(b, End())/' \
    'Numerical lookahead belongs to the next value' stdlib/encoding/{byte_view,json_stream}.rs.wvl
if [[ ${WVL_LIBRARY_JSON_LARGE:-0} == 1 ]]; then
    node --stack-size=256 "$d/encoding/json_decoder/limits.mjs" "$work/json_decoder.mjs"
fi
verify encoding json_object JsonObject 's/seen + 1/1/' \
    'Last value wins and names retain occurrence counts' stdlib/encoding/{byte_view,json_stream}.rs.wvl
if [[ ${WVL_LIBRARY_JSON_LARGE:-0} == 1 ]]; then
    node --stack-size=256 "$d/encoding/json_object/limits.mjs" "$work/json_object.mjs"
fi
verify encoding json_marshal JsonMarshal 's/n > Output_room(w)/n > Output_room(w) + 1/' \
    'Byte limits include the closing array bracket' \
    stdlib/text/{search,replace,parts,list,order}.rs.wvl \
    stdlib/encoding/{byte_view,json_stream,json_write}.rs.wvl
verify database scan SqlScan 's/if marker == "1"/if raw == ""/' \
    'An empty string and a SQL null remain distinct' stdlib/text/strconv.rs.wvl
bash "$d/database/pages/check.sh" "$wvl"
verify net media MediaType 's/list || get(m, key) != value/list/' \
    'Only identical duplicate media parameters may merge' stdlib/text/search.rs.wvl
verify net problem HttpProblem 's/JInt(code)/JInt(500)/' \
    'Status in the document matches the transport' \
    stdlib/text/{search,replace,parts,list,order}.rs.wvl \
    stdlib/encoding/{byte_view,json_stream,json_write,json_marshal}.rs.wvl
verify net problem_read ProblemRead 's/Problem_status(Received_problem(r)) == transport/true/' \
    'Transport mismatches expose no problem' \
    stdlib/text/{search,replace,parts,list,order}.rs.wvl \
    stdlib/encoding/{byte_view,json_stream,json_object,json_write,json_marshal}.rs.wvl stdlib/net/problem.rs.wvl
verify log record StructuredLog 's/Policy_maxBytes(p) - 1/Policy_maxBytes(p)/' \
    'The line feed consumes the last byte' \
    stdlib/text/{search,replace,parts,list,order}.rs.wvl \
    stdlib/encoding/{byte_view,json_stream,json_write,json_marshal}.rs.wvl
fi # library_group

if library_group text; then
verify encoding csv Csv 's/width > 0/width < 0/' \
    'A later short row is rejected without returning a prefix' stdlib/text/{search,replace,parts,list}.rs.wvl
for entry in invalidWriter incomplete atEof malformed tooFar negative; do
    if "$wvl" run --target js --entry "CsvChecks.$entry" \
        stdlib/text/{search,replace,parts,list}.rs.wvl stdlib/encoding/csv.rs.wvl \
        "$d/encoding/csv.rs.wvl" >"$work/failed" 2>&1; then
        echo "Unexpected success for $entry" >&2
        exit 1
    fi
    grep -q 'requires failed' "$work/failed" || { cat "$work/failed" >&2; exit 1; }
done
verify text order TextOrder 's/Pieces_get(b, j)) <= 0/Pieces_get(b, j)) < 0/' \
    'Stable sorting preserves input order within equal lengths' stdlib/text/{search,replace,parts,list,slice}.rs.wvl
if "$wvl" run --target js --entry OrderChecks.unsorted \
    stdlib/text/{search,replace,parts,list,slice,order}.rs.wvl "$d/text/order.rs.wvl" \
    >"$work/failed" 2>&1; then
    echo 'Unsorted search index accepted' >&2
    exit 1
fi
grep -q 'requires failed' "$work/failed" || { cat "$work/failed" >&2; exit 1; }
bash "$d/generate/packages.sh" "$wvl" --check >"$work/packages.txt"
echo "Checked $(wc -l <"$work/packages.txt" | tr -d ' ') public package paths"
verify text slice TextSlice 's/Slice_limit(s) - Slice_first(s)/Slice_stop(s) - Slice_first(s)/' \
    'An empty view can retain all backing entries' stdlib/text/{search,replace,parts,list}.rs.wvl
for entry in tooHigh hidden inverted negative escape; do
    if "$wvl" run --target js --entry "SliceChecks.$entry" \
        stdlib/text/{search,replace,parts,list,slice}.rs.wvl "$d/text/slice.rs.wvl" \
        >"$work/failed" 2>&1; then
        echo "Unexpected success for $entry" >&2
        exit 1
    fi
    grep -q 'requires failed' "$work/failed" || { cat "$work/failed" >&2; exit 1; }
done
fi # library_group

if library_group streams; then
if [[ ${WVL_LIBRARY_ROUNDING:-0} == 1 ]]; then
    "$work/oracle" rounding | node "$d/compare.mjs" "$work/float.mjs" FloatParse
fi
fi # library_group

if library_group scalar; then
if [[ -n ${WVL_LIBRARY_XGO_RANGE:-} ]]; then
    mkdir -p "$work/qiniu/xgo"
    cp "$WVL_LIBRARY_XGO_RANGE" "$work/qiniu/xgo/range.go"
    cp "$d/xgo/range.go" "$work/qiniu/main.go"
    (
        cd "$work/qiniu"
        shasum -a 256 -c - <<'SUM' >&2 || exit 1
420edd0d686ebbd3756eace96b2eaa248383fb8644e004adb70a3995afd8b579  xgo/range.go
SUM
        go mod init github.com/qiniu/x >&2
        go build -o "$work/xgo" .
    )
    "$work/xgo" | node "$d/compare.mjs" "$work/range.mjs" IntRange
    "$work/xgo" cursor | node "$d/compare.mjs" "$work/cursor.mjs" RangeCursor
fi
fi # library_group

diff -u "$work/expected" "$work/verified"
echo "Library group $selection verified $(wc -l <"$work/verified" | tr -d ' ') modules"
