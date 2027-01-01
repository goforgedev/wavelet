#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled" WVL_STDLIB="$PWD/stdlib"
d=tests/pi
"$wvl" format --check "$d" stdlib/pi/{endpoint_host,endpoint}.rs.wvl
mkdir -p "$work/node_modules/wavelet-node"
cp tests/live/worker/endpoint.mjs "$d/inbox.mjs" "$work/node_modules/wavelet-node/"
cp "$d"/{run,process,oracle}.mjs "$work/"
src=(stdlib/pi/{endpoint_host,endpoint}.rs.wvl "$d/inbox.rs.wvl")
"$wvl" web PiAgent "${src[@]}" "$d/agent.rs.wvl" -o "$work/agent.mjs"
node "$work/run.mjs"

# Reject reuse in the actual recursive service. No web module may escape.
reject() {
    sed 's/forward(ticket)/reuse(ticket, value)/' "$d/agent.rs.wvl" >"$work/reuse.rs.wvl"
    cat >>"$work/reuse.rs.wvl" <<WVL
fn reuse(ticket: Endpoint, value: Int) -> Bool needs { State }
{
    let moved = forward(ticket);
    $1
}
WVL
    if "$wvl" web PiAgent "${src[@]}" "$work/reuse.rs.wvl" \
        -o "$work/reuse.mjs" >"$work/log" 2>&1; then
        echo "accepted post-handoff use: $1" >&2
        exit 1
    fi
    grep -F 'duplicate linear use' "$work/log" || { cat "$work/log"; exit 1; }
    test ! -e "$work/reuse.mjs"
}
reject 'respond(ticket, value)'
reject 'forward(ticket)'

# Compile a separate executable for each fault. A missing test input,
# failed build, crash or timeout is not an expected diagnostic.
mutate() {
    sed "$1" "$d/agent.rs.wvl" >"$work/mutant.rs.wvl"
    if cmp -s "$d/agent.rs.wvl" "$work/mutant.rs.wvl"; then
        echo "mutation did not apply: $1" >&2
        exit 1
    fi
    rm "$work/agent.mjs"
    "$wvl" web PiAgent "${src[@]}" "$work/mutant.rs.wvl" -o "$work/agent.mjs"
    if node "$work/run.mjs" >"$work/log" 2>&1; then
        echo "accepted mutant: $1" >&2
        exit 1
    fi
    grep -F "$2" "$work/log" || { cat "$work/log"; exit 1; }
}
mutate 's/respond(ticket, value)/respond(ticket, value + 1)/' 'oracle mismatch'
mutate 's/forward(ticket)/abandon(ticket) \&\& false/' 'oracle mismatch'
mutate 's/selectAction(command, done), done)/selectAction(command, done), done + done)/' 'recursive count mismatch'
mutate 's/if done == 0/if done >= 0/' 'guarded choice delivered twice'
echo 'Pi handoff rejections and executable mutation controls passed'
