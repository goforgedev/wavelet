#!/usr/bin/env bash
# Independent Linux run. Include the operator's machine provenance with the log.
set -euo pipefail
cd "$(dirname "$0")/../.."
if [[ $(uname -s) != Linux || $(uname -m) != x86_64 ]]; then
    echo "Physical Linux x86-64 is required" >&2
    exit 2
fi
if ! command -v systemd-detect-virt >/dev/null; then
    echo "Missing systemd-detect-virt" >&2
    exit 2
fi
virt=$(systemd-detect-virt) && exit 2
if [[ $virt != none || ! -r /proc/cpuinfo ]] ||
   grep -qw hypervisor /proc/cpuinfo ||
   [[ $(node -p 'process.platform+"-"+process.arch') != linux-x64 ]]; then
    echo "Cannot qualify this host for native x86-64" >&2
    exit 2
fi
unset WVL_AMD64_IMAGE
wvl=$(realpath "$(command -v "${1:?pass the rebuilt compiler}")")
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$PWD/.no-reference"
git rev-parse HEAD
uname -srm
node --version
"$wvl" --version
sha256sum "$wvl"
"$wvl" targets check x86_64-linux
for test in targets/artifacts targets/adversarial resources/portable/chains \
    field/tail targets/stack targets/tail targets/tail-owner; do
    bash "tests/$test.sh" "$wvl" x86_64-linux
done
echo "Native checks passed. Attach independent hardware provenance for review."
