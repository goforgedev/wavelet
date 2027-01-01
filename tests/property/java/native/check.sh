#!/usr/bin/env bash
set -euo pipefail
compiler=$(command -v "$1")
case "$compiler" in /*) ;; *) compiler="$PWD/$compiler";; esac
d=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp "$d"/{identity.lawspec,MyImpl.java} "$work"
cp "$d/../../threshold.lawspec" "$work"
cd "$work"
unset WVL_COUNT WVL_CASE WVL_REPLAY WVL_SEED WVL_LAW
export WVL_REFERENCE="$work/disabled"
"$compiler" spec hegel identity.lawspec --target java --bindings MyImpl.java \
    -o suite --seed 73 --count 64
# The .java.lawspec projection must produce the same executable JVM suite.
"$compiler" spec convert identity.lawspec --to java
"$compiler" spec hegel lawspec-java/identity.java.lawspec --target java \
    --bindings MyImpl.java -o java-view --seed 73 --count 64
diff -r suite java-view
test -s suite/laws.json
test -x suite/test.sh
test ! -e suite/model.mjs
test ! -e suite/check.mjs
cmp MyImpl.java suite/MyImpl.java
grep -q 'MyImpl.copy(' suite/WaveletMain.java
grep -q 'MyImpl.echo(' suite/WaveletMain.java
if grep -Eq 'hegelLink|ProcessBuilder' suite/*.java; then exit 1; fi
bash java-view/test.sh > passed
test "$(grep -c 'passed=' passed)" = 4
grep 'lawCase1 passed=64 .*seed=73' passed
grep 'lawCase3 passed=1' passed
# Keep the generated law unchanged. Change only the actual Java implementation.
sed 's/return x;/return x >= 7 ? 0 : x;/' MyImpl.java >java-view/MyImpl.java
cd java-view
mvn -q -B org.apache.maven.plugins:maven-dependency-plugin:3.8.1:build-classpath \
    -Dmdep.outputFile=classpath
classpath=".:$(cat classpath)"
javac -proc:none -cp "$classpath" ./*.java
jvm=$(command -v java)
expect() {
    local status=0
    PATH=/nonexistent WVL_CHECK=/missing WVL_LAW=lawCase1 \
      "$jvm" --enable-native-access=ALL-UNNAMED -cp "$classpath" NativeLawCheck \
      >output 2>&1 || status=$?
    if [[ "$status" != "$1" ]] || ! grep -Eq "$2" output; then
        cat output >&2
        exit 1
    fi
}
expect 1 'WVL_CASE=7$'
blob=$(sed -n 's/^reproduction blob: //p' output)
test -n "$blob"
WVL_REPLAY="$blob" WVL_SEED=92 expect 1 'WVL_CASE=7$'
WVL_CASE=6 expect 0 'passed=1'
WVL_CASE=7 expect 1 'WVL_CASE=7$'
sed 's/return x;/throw new IllegalStateException("failed call");/' ../MyImpl.java >MyImpl.java
javac -proc:none MyImpl.java
expect 3 'infrastructure error: .*failed call'
cd ..
"$compiler" spec hegel threshold.lawspec --target java -o standalone
test -s standalone/WaveletMain.java
if "$compiler" spec hegel identity.lawspec --target java -o bad >logs 2>&1; then
    echo 'Unexpectedly accepted missing Java binding' >&2
    exit 1
fi
test ! -e bad
grep -E 'bindings' logs
echo 'Java methods, real compiler links, replay and rejection passed'
