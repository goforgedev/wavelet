#!/usr/bin/env bash
set -euo pipefail
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
base=$(cd "$(dirname "$0")/../../../.." && pwd)
export WVL_REFERENCE="$work/disabled"
src="$base/tools/property/java.rs.wvl"
"$1" run --entry JavaHegel.direct "$src" >"$work/NativeLawCheck.java"
"$1" run --entry JavaHegel.manifest "$src" >"$work/pom.xml"
cp "$base/tests/property/java/direct/NativeLaw.java" "$work"
cd "$work"
mvn -q -B org.apache.maven.plugins:maven-dependency-plugin:3.8.1:build-classpath \
    -Dmdep.outputFile=classpath
classpath=".:$(cat classpath)"
javac -cp "$classpath" NativeLaw*.java
jvm=$(command -v java)
unset WVL_LAW WVL_CASE WVL_REPLAY WVL_COUNT WVL_SEED SCENARIO
expect() {
    local status=0
    PATH=/nonexistent WVL_CHECK=/not-a-checker \
      "$jvm" --enable-native-access=ALL-UNNAMED -cp "$classpath" NativeLawCheck \
      >output 2>&1 || status=$?
    if [[ "$status" != "$1" ]] || ! grep -Eq "$2" output; then
        cat output >&2
        exit 1
    fi
    if [[ "$status" == 3 ]] && grep -q 'falsified' output; then
        cat output >&2
        exit 1
    fi
}
expect 0 'lawCase1 passed=64'
grep 'lawCase2 passed=64' output
grep 'lawCase3 passed=1' output
export WVL_LAW=lawCase1
SCENARIO=filtered expect 0 'discarded=[1-9]'
SCENARIO=threshold expect 1 'falsified lawCase1 seed=42 WVL_CASE=7$'
awk -F= '/^draw=/ && $2>7 {larger=1} END {exit !larger}' output
blob=$(sed -n 's/^reproduction blob: //p' output)
test -n "$blob"
SCENARIO=threshold WVL_REPLAY="$blob" WVL_SEED=99 expect 1 'WVL_CASE=7$'
test "$(grep '^draw=' output)" = 'draw=7'
SCENARIO=threshold WVL_CASE=7 expect 1 'WVL_CASE=7$'
SCENARIO=threshold WVL_CASE=6 expect 0 'passed=1'
WVL_REPLAY="$blob" expect 3 'infrastructure error'
SCENARIO=vacuous expect 3 'FilterTooMuch'
SCENARIO=broken expect 3 'intentional'
WVL_COUNT=0 expect 3 'positive'
WVL_LAW=missing expect 3 'no matching law'
echo 'Direct JVM Hegel draws, shrinking, replay and infrastructure controls passed'
